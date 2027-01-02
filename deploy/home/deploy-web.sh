#!/usr/bin/env bash
# 집 서버에서 실행한다. chagok-web 을 이 서버에서 빌드해 nginx 로 띄운다. deploy.sh 를 먼저 한 번 실행해야 한다
#   ./deploy/home/deploy-web.sh                  # chagok-web 의 main
#   ./deploy/home/deploy-web.sh <커밋 또는 태그>
# 새 웹이 열리지 않으면 이전 이미지로 되돌리고 exit 1
set -euo pipefail

APP_DIR="$(cd "$(dirname "$0")/../.." && pwd)"
IMAGE_ENV="$APP_DIR/.image.env"
WEB_GIT="$APP_DIR/.web.git"
WEB_REPO="${WEB_REPO:-https://github.com/Team-chagok/chagok-web.git}"
cd "$APP_DIR"

compose() { bash "$APP_DIR/deploy/home/compose.sh" "$@" < /dev/null; }
up() { WEB_IMAGE="$1" compose up -d --no-deps --wait --wait-timeout 60 nginx; }
opens() { curl -fsS -m 10 "http://127.0.0.1:${HOME_PORT:-8081}/" | grep -q 'id="root"'; }

grep -q '^API_IMAGE=.' "$IMAGE_ENV" 2>/dev/null || { echo "❌ deploy/home/deploy.sh 를 먼저 실행해 주세요"; exit 1; }
exec 9> "$APP_DIR/.deploy.lock"
flock -n 9 || { echo "❌ 다른 배포가 진행 중입니다"; exit 1; }

[ -d "$WEB_GIT" ] || git clone -q --bare "$WEB_REPO" "$WEB_GIT"
git -C "$WEB_GIT" fetch -q --prune --tags origin '+refs/heads/*:refs/heads/*'
SHA="$(git -C "$WEB_GIT" rev-parse --verify --short=12 "${1:-main}^{commit}")"
MAP_ID="$(sed -n 's/^VITE_NAVER_MAP_CLIENT_ID=//p' .env | tail -1)"
# 지도 키나 빌드 방법만 바뀌어도 다른 이미지가 되게 한다. 태그가 같으면 이전 이미지로 되돌릴 수 없다
BUILD="$( { cat deploy/home/web.Dockerfile; echo "$MAP_ID"; } | sha256sum | cut -c1-6)"
NEW_IMAGE="chagok-home-web:$SHA-$BUILD"
PREV_IMAGE="$(sed -n 's/^WEB_IMAGE=//p' "$IMAGE_ENV")"

echo "▶ 웹 이미지 만들기 $NEW_IMAGE"
WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT
git -C "$WEB_GIT" archive "$SHA" | tar -x -C "$WORK"
cp deploy/home/web.Dockerfile "$WORK/Dockerfile"
docker build -q -t "$NEW_IMAGE" --build-arg VITE_NAVER_MAP_CLIENT_ID="$MAP_ID" "$WORK" > /dev/null

echo "▶ 웹 바꾸기"
if up "$NEW_IMAGE" && opens; then
    { grep -v '^WEB_IMAGE=' "$IMAGE_ENV"; echo "WEB_IMAGE=$NEW_IMAGE"; } > "$IMAGE_ENV.new"
    mv "$IMAGE_ENV.new" "$IMAGE_ENV"
    docker image ls --format '{{.Repository}}:{{.Tag}}' chagok-home-web \
        | grep -vxF -e "$NEW_IMAGE" -e "${PREV_IMAGE:-$NEW_IMAGE}" | xargs -r docker image rm > /dev/null || true
    echo "✅ 웹 배포 완료: $NEW_IMAGE"
    exit 0
fi

echo "❌ 웹이 열리지 않습니다"
if [ -n "$PREV_IMAGE" ]; then
    echo "↩ 이전 웹으로 롤백: $PREV_IMAGE"
    if up "$PREV_IMAGE" && opens; then echo "↩ 롤백 완료"; else echo "⚠ 롤백 후에도 열리지 않습니다. 직접 확인이 필요합니다"; fi
else
    echo "⚠ 첫 웹 배포라 되돌릴 이미지가 없습니다"
fi
exit 1
