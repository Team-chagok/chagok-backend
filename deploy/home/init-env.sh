#!/usr/bin/env bash
# 집 서버에서 처음 한 번 실행한다. 비밀값을 새로 만들어 .env 에 적는다. 이미 있으면 건드리지 않는다
#   ./deploy/home/init-env.sh https://example.com
# 앱(Capacitor) 출처 두 개는 항상 넣는다: Android https://localhost, iOS capacitor://localhost
set -euo pipefail

WEB_ORIGIN="${1:?사용법: init-env.sh <웹 주소, 예: https://example.com>}"
APP_DIR="$(cd "$(dirname "$0")/../.." && pwd)"
ENV_FILE="$APP_DIR/.env"

[[ "$WEB_ORIGIN" =~ ^https?://[^/]+$ ]] || { echo "❌ 웹 주소는 https://example.com 처럼 끝에 / 없이 적어 주세요" >&2; exit 1; }
[ ! -e "$ENV_FILE" ] || { echo "❌ $ENV_FILE 가 이미 있습니다. 덮어쓰면 DB 에 접속할 수 없게 되므로 멈춥니다" >&2; exit 1; }

umask 077
cat > "$ENV_FILE" <<ENV
# 집 서버 비밀값. git 에 올리지 않는다
# POSTGRES_PASSWORD 는 DB 를 처음 만들 때 정해진다. 여기만 바꾸면 접속이 안 된다
POSTGRES_PASSWORD=$(openssl rand -hex 24)
SECRET_KEY=$(openssl rand -hex 32)
CORS_ORIGINS=["$WEB_ORIGIN","https://localhost","capacitor://localhost"]
# Cloudflare 대시보드에서 터널을 만들면 나오는 토큰. 비어 있으면 터널을 켜지 않는다
TUNNEL_TOKEN=
# 네이버 지도 Client ID. 바꾸면 deploy-web.sh 를 다시 실행한다
VITE_NAVER_MAP_CLIENT_ID=
ENV
echo "✅ $ENV_FILE 를 만들었습니다 (값은 화면에 보이지 않습니다)"
