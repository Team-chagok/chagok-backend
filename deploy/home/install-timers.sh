#!/usr/bin/env bash
# 막힘 알림(22:00)과 백업(04:00) 타이머를 등록한다. 다시 실행하면 새 내용으로 바뀐다
#   ./deploy/home/install-timers.sh
# cron 대신 systemd 를 쓰는 이유: Ubuntu 의 cron 은 CRON_TZ 를 지원하지 않아, 서버 시간대(UTC)로 실행된다
set -euo pipefail

APP_DIR="$(cd "$(dirname "$0")/../.." && pwd)"
UNIT_DIR="$HOME/.config/systemd/user"
mkdir -p "$UNIT_DIR"

# docker 그룹을 추가한 뒤 재부팅하지 않았으면 systemd 쪽에는 권한이 아직 없다. 그대로 등록하면 알림과 백업이 조용히 실패한다
if ! systemd-run --user --wait --quiet docker info > /dev/null 2>&1; then
    echo "❌ 타이머가 Docker 에 접근할 수 없습니다. 서버를 재부팅한 뒤 다시 실행해 주세요" >&2
    exit 1
fi

for unit in "$APP_DIR"/deploy/home/systemd/*; do
    sed "s|@APP_DIR@|$APP_DIR|g" "$unit" > "$UNIT_DIR/$(basename "$unit")"
done

systemctl --user daemon-reload
systemctl --user enable --now chagok-block-alert.timer chagok-backup.timer
if [ "$(loginctl show-user "$USER" -p Linger --value)" != "yes" ]; then
    echo "⚠ 로그아웃하면 타이머가 멈춥니다. 이 명령을 실행해 주세요: sudo loginctl enable-linger $USER"
fi
systemctl --user list-timers --no-pager 'chagok-*'
