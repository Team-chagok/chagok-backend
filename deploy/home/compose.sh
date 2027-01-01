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

# 이름을 고정해야 폴더 이름이 바뀌어도 같은 볼륨(DB)을 쓴다. 시험할 때만 COMPOSE_PROJECT_NAME 으로 바꾼다
exec docker compose --project-name "${COMPOSE_PROJECT_NAME:-chagok-home}" --project-directory "$APP_DIR" \
    --env-file "$APP_DIR/.env" --env-file "$APP_DIR/.image.env" \
    -f "$APP_DIR/docker-compose.home.yml" ${profiles[@]+"${profiles[@]}"} "$@"
