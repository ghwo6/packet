#!/bin/bash
# 실습 B 실행: SSLKEYLOGFILE + tcpdump
cd "$(dirname "$0")"
source ./env-check.sh
[ -n "$1" ] && export TARGET_URL="$1"
rm -rf out/lab-b && mkdir -p out/lab-b
docker compose --profile b up -d --build keylog-gw
docker compose --profile b run --rm -T --build keylog-client
docker compose --profile b stop keylog-gw
docker compose --profile b run --rm -T --build keylog-analyze
echo
echo "=== [B-4] JS 포매팅 (out/lab-b/js-pretty, 원본 objects/는 그대로) ==="
# MSYS_NO_PATHCONV: Git Bash가 /out/... 인자를 C:/Program Files/Git/out/... 로 바꾸는 것을 막음
MSYS_NO_PATHCONV=1 docker compose --profile b run --rm -T --build js-fmt /out/lab-b/objects /out/lab-b/js-pretty
docker compose --profile b down
