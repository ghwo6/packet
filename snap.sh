#!/bin/bash
# 대화형 모드에서 '지금 이 순간'까지의 결과를 파일로 정리하고 요약 출력
# 사용법: bash snap.sh [도메인]   예) bash snap.sh github.com  (화면 출력만 거름. 파일은 전체)
cd "$(dirname "$0")"
source ./env-check.sh
F="${1:-.}"
running() { docker ps --format '{{.Names}}' | grep -q "^packet-$1-"; }

if running live-mitm-gw; then
  MODE=a; D=out/live-a
  # 실습 A는 애드온이 실시간으로 requests.log, auth.log, js/를 쓰고 있음 -> 포매팅만
elif running live-keylog-gw; then
  MODE=b; D=out/live-b
  echo "지금까지의 캡처를 세션 키로 복호화하는 중..."
  docker compose --profile live-b run --rm -T --build live-analyze 2>&1 | grep -Ev '^#|=>|Container|Network|Built|Building|build'
else
  echo "실행 중인 대화형 모드가 없습니다. 먼저 bash live-a.sh 또는 bash live-b.sh"; exit 1
fi

# MSYS_NO_PATHCONV: Git Bash가 /out/... 인자를 Windows 경로로 바꾸는 것을 막음
MSYS_NO_PATHCONV=1 docker compose --profile live-$MODE run --rm -T --build js-fmt "/$D/js" "/$D/js-pretty" 2>&1 \
  | grep -E '포매팅 완료|실패'

echo
echo "=== 요청 (최근 15개, 필터: $F) ==="
grep -i -- "$F" "$D/requests.log" 2>/dev/null | tail -15 | sed 's/^/  /'
echo
echo "=== 인증 관련 (쿠키, 토큰, 로그인 폼 / 값은 가림, 최근 5건, 필터: $F) ==="
awk -v f="$F" 'BEGIN{IGNORECASE=1} /^[^ ]/ {show = (tolower($0) ~ tolower(f))} show' "$D/auth.log" 2>/dev/null \
  | awk '/^[^ ]/{n++} {buf[n] = buf[n] $0 "\n"} END {for (i = (n > 5 ? n - 4 : 1); i <= n; i++) printf "%s", buf[i]}' \
  | sed 's/^/  /'
echo
echo "파일: $D/requests.log, $D/auth.log, $D/js-pretty/ (JS $(ls "$D/js" 2>/dev/null | wc -l)개)"
if [ $MODE = a ] && [ -f "$D/bodies-index.tsv" ]; then
  echo "응답 본문(원문): $D/bodies/ $(ls "$D/bodies" 2>/dev/null | wc -l)개, 색인 $D/bodies-index.tsv. live-stop.sh 때 삭제 (남기려면 --keep-bodies)"
fi
[ $MODE = a ] && echo "원문은 mitmweb(http://127.0.0.1:8081)에서만 볼 수 있습니다."
[ $MODE = b ] && echo "원문은 $D/capture.pcap + sslkeys.log (Wireshark). live-stop 때 삭제됩니다."
