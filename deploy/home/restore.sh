#!/usr/bin/env bash
# 백업으로 DB 와 제보 사진을 되살린다 (#6). 주민이 한 명이라도 있는 DB 에는 실행되지 않는다
#   ./deploy/home/restore.sh ~/chagok-backups/chagok-home/20270102-040000
# 새 서버에서는 init-env.sh → deploy.sh 로 빈 서비스를 먼저 띄운 뒤에 실행한다
set -euo pipefail

SRC="$(cd "${1:?사용법: restore.sh <백업 폴더>}" && pwd)"
APP_DIR="$(cd "$(dirname "$0")/../.." && pwd)"

compose() { bash "$APP_DIR/deploy/home/compose.sh" "$@"; }
sql() { compose exec -T db psql -U chagok -d "$1" -qAt -v ON_ERROR_STOP=1 "${@:2}"; }

echo "▶ 백업 파일 확인"
(cd "$SRC" && sha256sum --quiet -c SHA256SUMS)

compose up -d --wait --wait-timeout 180 db < /dev/null
if [ "$(sql chagok -c "SELECT to_regclass('public.residents') IS NOT NULL" < /dev/null)" = "t" ] \
    && [ "$(sql chagok -c 'SELECT count(*) FROM residents' < /dev/null)" != "0" ]; then
    echo "❌ 이 DB 에는 이미 주민이 있습니다. 덮어쓰지 않고 멈춥니다" >&2
    exit 1
fi

echo "▶ DB 복구"
compose stop nginx api < /dev/null
# postgis 이미지가 미리 만들어 둔 확장과 겹치지 않게, 빈 DB 를 새로 만들어 넣는다
sql postgres -c 'DROP DATABASE chagok WITH (FORCE)' -c 'CREATE DATABASE chagok TEMPLATE template0' < /dev/null
compose exec -T db pg_restore -U chagok -d chagok --no-owner --exit-on-error < "$SRC/db.dump"

echo "▶ 제보 사진 복구"
compose run --rm -T --no-deps api tar -C /app/data/vehicle-reports -xzf - < "$SRC/reports.tar.gz"

echo "▶ 행 수 비교"
if ! diff "$SRC/counts.txt" <(sql chagok < "$APP_DIR/deploy/home/counts.sql"); then
    echo "⚠ 백업할 때와 행 수가 다릅니다. 백업하는 동안 바뀐 것인지 확인해 주세요" >&2
fi

echo "▶ 마이그레이션과 시작"
compose run --rm -T --no-deps api alembic upgrade head < /dev/null
compose up -d --wait --wait-timeout 120 < /dev/null
echo "✅ 복구 완료: $SRC"
