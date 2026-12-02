#!/bin/bash
# 실습 B 실행: SSLKEYLOGFILE + tcpdump
cd "$(dirname "$0")"
[ -n "$1" ] && export TARGET_URL="$1"
rm -rf out/lab-b && mkdir -p out/lab-b
docker compose --profile b up -d --build keylog-gw
docker compose --profile b run --rm -T --build keylog-client
docker compose --profile b stop keylog-gw
docker compose --profile b run --rm -T --build keylog-analyze
docker compose --profile b down
