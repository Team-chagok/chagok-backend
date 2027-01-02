#!/usr/bin/env bash
# 집 서버에서 실행한다. 지금 받아 둔 커밋을 이 서버에서 이미지로 만들어 배포한다
#   git pull && ./deploy/home/deploy.sh          # 지금 커밋
#   ./deploy/home/deploy.sh <커밋 또는 태그>       # 특정 커밋
#
# 1) 설정 확인 → 2) 이미지 만들기 → 3) 백업 → 4) alembic upgrade head
# 5) 재시작 → 6) 상태 확인. 실패하면 이전 이미지로 되돌리고 exit 1
# 롤백은 이미지만 되돌린다. 마이그레이션은 이전 코드와도 호환되게 작성한다
set -euo pipefail

APP_DIR="$(cd "$(dirname "$0")/../.." && pwd)"
IMAGE_ENV="$APP_DIR/.image.env"
cd "$APP_DIR"

# 입력을 막아 둔다. 안 그러면 ssh 로 넘긴 스크립트의 나머지를 docker compose 가 읽어 버린다
compose() { bash "$APP_DIR/deploy/home/compose.sh" "$@" < /dev/null; }
env_value() { sed -n "s/^$1=//p" "$APP_DIR/.env" | tail -1; }
up() { API_IMAGE="$1" compose up -d --remove-orphans --wait --wait-timeout 120; }

[ -f .env ] || { echo "❌ .env 가 없습니다. deploy/home/init-env.sh 를 먼저 실행해 주세요"; exit 1; }
# 공개 저장소에 있는 기본값으로는 배포하지 않는다
SECRET="$(env_value SECRET_KEY)"
if [ "${#SECRET}" -lt 32 ] || [[ "$SECRET" == change-me* ]]; then
    echo "❌ SECRET_KEY 가 기본값이거나 32자보다 짧습니다"; exit 1
fi
[ "$(env_value POSTGRES_PASSWORD)" != "chagok" ] || { echo "❌ POSTGRES_PASSWORD 가 공개된 기본값입니다"; exit 1; }

exec 9> "$APP_DIR/.deploy.lock"
flock -n 9 || { echo "❌ 다른 배포가 진행 중입니다"; exit 1; }

SHA="$(git rev-parse --verify --short=12 "${1:-HEAD}^{commit}")"
NEW_IMAGE="chagok-api:$SHA"
touch "$IMAGE_ENV"
PREV_IMAGE="$(sed -n 's/^API_IMAGE=//p' "$IMAGE_ENV")"

echo "▶ 이미지 만들기 $NEW_IMAGE"
# 작업 폴더가 아니라 커밋된 내용만 넣는다
git archive --format=tar "$SHA" | docker build -q -t "$NEW_IMAGE" - > /dev/null

echo "▶ DB 시작"
API_IMAGE="$NEW_IMAGE" compose up -d --wait --wait-timeout 180 db

if [ -n "$PREV_IMAGE" ]; then
    echo "▶ 배포 전 백업"
    bash "$APP_DIR/deploy/home/backup.sh"
fi

echo "▶ 마이그레이션 (alembic upgrade head)"
# 실패하면 set -e 로 여기서 멈춘다. 돌고 있던 컨테이너는 그대로 둔다
API_IMAGE="$NEW_IMAGE" compose run --rm -T --no-deps api alembic upgrade head

echo "▶ 재시작"
if up "$NEW_IMAGE"; then
    # 웹 이미지(WEB_IMAGE) 줄은 그대로 둔다
    { grep -v '^API_IMAGE=' "$IMAGE_ENV" || true; echo "API_IMAGE=$NEW_IMAGE"; } > "$IMAGE_ENV.new"
    mv "$IMAGE_ENV.new" "$IMAGE_ENV"
    # 이 서버에는 다른 프로젝트도 있으니 chagok-api 이미지만 정리한다. 지금 것과 바로 전 것은 남긴다
    docker image ls --format '{{.Repository}}:{{.Tag}}' chagok-api \
        | grep -E '^chagok-api:[0-9a-f]{12}$' | grep -vxF -e "$NEW_IMAGE" -e "${PREV_IMAGE:-$NEW_IMAGE}" \
        | xargs -r docker image rm > /dev/null || true
    echo "✅ 배포 완료: $NEW_IMAGE"
    exit 0
fi

echo "❌ 상태 확인 실패. 최근 로그:"
API_IMAGE="$NEW_IMAGE" compose logs --tail 60 api || true

if [ -n "$PREV_IMAGE" ]; then
    echo "↩ 이전 이미지로 롤백: $PREV_IMAGE"
    if up "$PREV_IMAGE"; then echo "↩ 롤백 완료"; else echo "⚠ 롤백 후에도 상태 확인 실패. 직접 확인이 필요합니다"; fi
else
    echo "⚠ 첫 배포라 되돌릴 이미지가 없습니다"
fi
exit 1
