#!/usr/bin/env bash
# DB 와 제보 사진을 백업한다 (#6). 매일 04:00 KST 에 타이머가 실행하고, 배포 전에도 실행된다
#   ./deploy/home/backup.sh
#
# 결과: $BACKUP_DIR/20270102-040000/{db.dump, reports.tar.gz, counts.txt, SHA256SUMS}
# ⚠ 같은 디스크에 쌓인다. 디스크 고장에 대비하려면 다른 곳에도 암호화해서 복사해야 한다
# ⚠ 주민 개인정보가 들어 있다. KEEP_DAYS 는 개인정보 처리방침의 보관 기간과 맞춘다
set -euo pipefail
umask 077

APP_DIR="$(cd "$(dirname "$0")/../.." && pwd)"
BACKUP_DIR="${BACKUP_DIR:-$HOME/chagok-backups/${COMPOSE_PROJECT_NAME:-chagok-home}}"
KEEP_DAYS="${KEEP_DAYS:-14}"

compose() { bash "$APP_DIR/deploy/home/compose.sh" "$@" < /dev/null; }

NAME="$(TZ=Asia/Seoul date +%Y%m%d-%H%M%S)"
WORK="$BACKUP_DIR/.partial-$NAME"
mkdir -p "$WORK"
trap 'rm -rf "$WORK"' EXIT   # 중간에 실패하면 반쪽짜리 백업을 남기지 않는다

compose exec -T db pg_dump -U chagok -d chagok -Fc > "$WORK/db.dump"
bash "$APP_DIR/deploy/home/compose.sh" exec -T db psql -U chagok -d chagok -qAt -v ON_ERROR_STOP=1 \
    < "$APP_DIR/deploy/home/counts.sql" > "$WORK/counts.txt"
compose run --rm -T --no-deps api tar -C /app/data/vehicle-reports -czf - . > "$WORK/reports.tar.gz"

# 읽을 수 있는 파일인지 확인한 것만 백업으로 친다
bash "$APP_DIR/deploy/home/compose.sh" exec -T db pg_restore --list < "$WORK/db.dump" > /dev/null
tar -tzf "$WORK/reports.tar.gz" > /dev/null
[ -s "$WORK/counts.txt" ] || { echo "❌ 표가 하나도 없습니다. 마이그레이션된 DB 인지 확인해 주세요" >&2; exit 1; }
(cd "$WORK" && sha256sum db.dump reports.tar.gz counts.txt > SHA256SUMS)

mv "$WORK" "$BACKUP_DIR/$NAME"
# 새 백업이 성공한 뒤에만 오래된 것을 지운다
find "$BACKUP_DIR" -mindepth 1 -maxdepth 1 -type d -name '20??????-??????' -mtime "+$KEEP_DAYS" -exec rm -rf {} +
echo "✅ 백업 완료: $BACKUP_DIR/$NAME ($(du -sh "$BACKUP_DIR/$NAME" | cut -f1))"
