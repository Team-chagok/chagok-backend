# 집 서버 설치와 운영

웹, API, DB, nginx를 집 서버 한 대에서 돌리고, 밖에서는 Cloudflare Tunnel로만 들어온다. 공유기에 포트를 열지 않는다.

```
휴대폰·브라우저 ─https→ Cloudflare ─터널→ cloudflared → nginx ─ /api/ → api → db
                                                       └ 나머지 → 웹 화면
```

## 처음 설치
필요한 것: Ubuntu, Docker(compose 포함), git. 실행하는 계정이 `docker` 그룹에 있어야 한다. `docker-buildx`도 설치해 두면 좋다 (`sudo apt install docker-buildx`). 없으면 곧 사라질 예전 방식으로 이미지를 만든다.

첫 배포는 라이브러리를 내려받느라 10분쯤 걸린다. 그다음부터는 `requirements.txt`가 바뀔 때만 오래 걸린다.

```bash
git clone -b main https://github.com/Team-chagok/chagok-backend.git ~/chagok
cd ~/chagok
./deploy/home/init-env.sh https://chagokparking.com   # 비밀값을 새로 만들어 .env 에 적는다
./deploy/home/deploy.sh                             # 이미지 만들기 → 마이그레이션 → 시작
./deploy/home/deploy-web.sh                         # chagok-web 을 빌드해 띄우기
./deploy/home/install-timers.sh                     # 막힘 알림 22:00, 백업 04:00 (한국 시각)
curl http://127.0.0.1:8081/health                   # 서버 안에서 확인
```

`install-timers.sh`가 Docker에 접근할 수 없다고 하면 서버를 재부팅하고 다시 실행한다. `docker` 그룹을 추가한 뒤 재부팅하지 않은 서버에서 생긴다.

체험 데이터(`app.jobs.seed_demo`)는 넣지 않는다. 관리자 계정과 비밀번호가 공개 저장소에 있어 누구나 로그인할 수 있게 된다.

## 도메인 연결
1. Cloudflare 대시보드에서 터널을 만들고 토큰을 `.env`의 `TUNNEL_TOKEN`에 적는다.
2. 터널의 공개 주소를 `chagokparking.com` → `http://nginx:80`으로 잡는다.
3. `./deploy/home/compose.sh up -d --wait`를 실행하면 `cloudflared`가 켜진다.
4. 집 밖의 휴대폰에서 `https://chagokparking.com`를 연다.

웹 주소가 바뀌면 `.env`의 `CORS_ORIGINS`를 고치고 같은 명령을 다시 실행한다.

## 새 버전 배포
```bash
cd ~/chagok && git pull && ./deploy/home/deploy.sh
```
웹만 바뀌었으면 `./deploy/home/deploy-web.sh`를 실행한다. 네이버 지도 키(`.env`의 `VITE_NAVER_MAP_CLIENT_ID`)를 바꿨을 때도 같다.

백엔드는 배포 전에 백업하고, 상태 확인에 실패하면 이전 이미지로 되돌린다. 되돌리는 것은 이미지뿐이므로 마이그레이션은 이전 코드와도 맞게 작성한다.

## 자주 쓰는 명령
| 하려는 일 | 명령 |
|---|---|
| 상태 보기 | `./deploy/home/compose.sh ps` |
| 로그 보기 | `./deploy/home/compose.sh logs -f api` |
| DB 접속 | `./deploy/home/compose.sh exec db psql -U chagok chagok` |
| 지금 백업 | `./deploy/home/backup.sh` |
| 타이머 확인 | `systemctl --user list-timers 'chagok-*'` |
| 타이머 기록 | `journalctl --user -u chagok-backup -u chagok-block-alert` |

## 백업과 복구
`~/chagok-backups/chagok-home/<날짜-시각>/`에 DB, 제보 사진, 표별 행 수가 쌓이고 14일이 지나면 지워진다. 주민 개인정보가 들어 있어 만든 계정만 읽을 수 있다.

**같은 디스크에 있으므로 디스크가 고장 나면 백업도 같이 잃는다.** 다른 곳에 암호화해서 복사하는 방법은 아직 정하지 않았다 (#6).

새 서버에서 되살리는 순서:
```bash
./deploy/home/init-env.sh https://chagokparking.com
./deploy/home/deploy.sh
./deploy/home/deploy-web.sh
./deploy/home/restore.sh <백업 폴더>
```
주민이 한 명이라도 있는 DB에는 복구가 실행되지 않는다. 새로 만든 `SECRET_KEY`를 쓰면 모두 다시 로그인해야 한다.

## 시험해 보기
이름과 포트를 바꾸면 운영과 섞이지 않는 환경이 따로 뜬다. 다른 폴더에 받아서 실행한다.
```bash
export COMPOSE_PROJECT_NAME=chagok-trial HOME_PORT=8091
./deploy/home/init-env.sh https://chagokparking.com && ./deploy/home/deploy.sh
./deploy/home/compose.sh down -v    # 끝나면 DB 까지 지운다. 운영(chagok-home)에서는 거부된다
```
