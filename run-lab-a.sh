#!/bin/bash
# 실습 A 실행: mitmproxy
cd "$(dirname "$0")"
source ./env-check.sh
[ -n "$1" ] && export TARGET_URL="$1"
rm -rf out/lab-a && mkdir -p out/lab-a out/certs
docker compose --profile a up -d --build mitm-gw
docker compose --profile a run --rm -T --build mitm-client
echo
echo "=== [A-4] 1번(mitm-gw)이 본 것 ==="
echo "- 1번 로그 중 TLS 거부 기록:"
docker compose --profile a logs mitm-gw 2>/dev/null | grep -i "trust\|handshake failed" | head -3 | sed 's/^/    /'
echo "- 가로챈 요청 수: $(wc -l < out/lab-a/requests.log)"
head -15 out/lab-a/requests.log | sed 's/^/    /'
echo "- 저장된 JS 파일 (out/lab-a/js):"
ls -S out/lab-a/js | head -10 | while read -r f; do echo "    $f ($(wc -c < "out/lab-a/js/$f") bytes)"; done
echo
echo "=== [A-6] JS 포매팅 (out/lab-a/js-pretty, 원본 js/는 그대로) ==="
# MSYS_NO_PATHCONV: Git Bash가 /out/... 인자를 C:/Program Files/Git/out/... 로 바꾸는 것을 막음
MSYS_NO_PATHCONV=1 docker compose --profile a run --rm -T --build js-fmt /out/lab-a/js /out/lab-a/js-pretty
docker compose --profile a down
