# 집 서버용 웹 이미지. deploy-web.sh 가 chagok-web 커밋과 함께 넘겨서 만든다
FROM node:22-alpine AS build
WORKDIR /w
COPY package.json package-lock.json ./
RUN npm ci --no-audit --no-fund
COPY . .
# 웹과 API 가 같은 도메인이라 주소 없이 경로만 쓴다
ARG VITE_NAVER_MAP_CLIENT_ID=""
ENV VITE_USE_MOCK=false VITE_API_BASE_URL=/api/v1 VITE_NAVER_MAP_CLIENT_ID=$VITE_NAVER_MAP_CLIENT_ID
RUN npm run build

FROM nginx:1.27-alpine
COPY --from=build /w/dist /srv/web
