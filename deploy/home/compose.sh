#!/usr/bin/env bash
# 집 서버 compose 래퍼. 지금 배포된 이미지(.image.env)와 비밀값(.env)으로 docker compose 를 실행한다
#   ./deploy/home/compose.sh ps
#   ./deploy/home/compose.sh logs -f api
#   ./deploy/home/compose.sh exec db psql -U chagok chagok
set -euo pipefail

APP_DIR="$(cd "$(dirname "$0")/../.." && pwd)"
[ -f "$APP_DIR/.env" ] || { echo "❌ $APP_DIR/.env 가 없습니다. deploy/home/init-env.sh 를 먼저 실행해 주세요" >&2; exit 1; }
touch "$APP_DIR/.image.env"

profiles=()
if grep -qE '^TUNNEL_TOKEN=.+' "$APP_DIR/.env"; then
    profiles=(--profile tunnel)
fi

PROJECT="${COMPOSE_PROJECT_NAME:-chagok-home}"
# 운영 DB 와 제보 사진은 볼륨에 있다. 볼륨까지 지우는 명령은 시험 환경에서만 실행한다
if [ "$PROJECT" = "chagok-home" ] && [ "${1:-}" = "down" ] && [[ " $* " =~ \ (-v|--volumes)\  ]]; then
    echo "❌ 운영 DB 가 지워지는 명령이라 실행하지 않습니다" >&2
    exit 1
fi

# 파일을 연결만 하면 내용이 바뀌어도 compose 가 모른다. 값으로 넘겨 알게 한다
NGINX_CONF_SUM="$(cksum < "$APP_DIR/deploy/home/nginx.conf" | tr ' ' -)"
export NGINX_CONF_SUM

# 이름을 고정해야 폴더 이름이 바뀌어도 같은 볼륨(DB)을 쓴다. 시험할 때만 COMPOSE_PROJECT_NAME 으로 바꾼다
exec docker compose --project-name "$PROJECT" --project-directory "$APP_DIR" \
    --env-file "$APP_DIR/.env" --env-file "$APP_DIR/.image.env" \
    -f "$APP_DIR/docker-compose.home.yml" ${profiles[@]+"${profiles[@]}"} "$@"
