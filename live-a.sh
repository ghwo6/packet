#!/bin/bash
# 대화형 실습 A 시작: 직접 서핑하면서 mitmweb으로 실시간 확인
#   브라우저 화면: http://127.0.0.1:3000
#   mitmweb     : http://127.0.0.1:8081
#
# 사용법: bash live-a.sh [--save-bodies] [--save-domain=a.com,b.com] [--save-types=text/html,image/] [--save-max-mb=20]
#   --save-bodies      응답 본문 원본을 out/live-a/bodies/에 저장 (기본: 저장 안 함)
#   --save-domain=...  이 도메인(하위 도메인 포함)만 저장. 지정 권장 (안 하면 광고/트래커까지 전부)
#   --save-types=...   Content-Type 앞부분 일치로 거름 (예: text/html,application/json,image/)
#   --save-max-mb=N    N MB보다 큰 본문은 저장하지 않음 (기본 20)
#   환경변수 SAVE_BODIES=1, SAVE_DOMAIN, SAVE_TYPES, SAVE_MAX_MB로도 지정 가능
cd "$(dirname "$0")"
source ./env-check.sh

export SAVE_BODIES="${SAVE_BODIES:-0}" SAVE_DOMAIN="${SAVE_DOMAIN:-}" SAVE_TYPES="${SAVE_TYPES:-}" SAVE_MAX_MB="${SAVE_MAX_MB:-20}"
for a in "$@"; do
  case "$a" in
    --save-bodies)    SAVE_BODIES=1 ;;
    --save-domain=*)  SAVE_DOMAIN="${a#*=}" ;;
    --save-types=*)   SAVE_TYPES="${a#*=}" ;;
    --save-max-mb=*)  SAVE_MAX_MB="${a#*=}" ;;
    *) echo "알 수 없는 옵션: $a"; sed -n '6,10p' "$0"; exit 1 ;;
  esac
done
if [ "$SAVE_BODIES" != 1 ] && { [ -n "$SAVE_DOMAIN" ] || [ -n "$SAVE_TYPES" ]; }; then
  echo "참고: --save-domain/--save-types는 --save-bodies와 함께 써야 적용됩니다. 지금은 본문을 저장하지 않습니다."
fi

bash live-stop.sh --quiet                 # 이전 세션의 프로필과 민감한 원본 정리 (매번 새로 시작)
rm -rf out/live-a && mkdir -p out/live-a out/certs

echo "대화형 A 시작 중... (첫 실행은 브라우저 이미지 빌드로 몇 분 걸림)"
if ! UP=$(docker compose --profile live-a up -d --build 2>&1); then
  echo "시작 실패. 마지막 메시지:"; echo "$UP" | tail -15 | sed 's/^/  /'; exit 1
fi

wait_http() {   # $1=URL, $2=이름
  for i in $(seq 120); do
    curl -s -o /dev/null --max-time 2 "$1" && { echo "  $2 준비됨: $1"; return 0; }
    sleep 1
  done
  echo "  $2 응답 없음: $1 (docker compose --profile live-a logs 로 확인)"; return 1
}
wait_http http://127.0.0.1:8081 "mitmweb (1번이 본 것)"
wait_http http://127.0.0.1:3000 "브라우저 화면 (2번)"

if [ "$SAVE_BODIES" = 1 ]; then
  echo
  echo "응답 본문 저장: 켜짐 -> out/live-a/bodies/ (색인: bodies-index.tsv)"
  echo "  도메인: ${SAVE_DOMAIN:-전체}   종류: ${SAVE_TYPES:-전체}   최대: ${SAVE_MAX_MB}MB"
  [ -z "$SAVE_DOMAIN" ] && echo "  주의: 도메인을 지정하지 않아 광고/트래커 응답까지 모두 저장됩니다. --save-domain=사이트 권장"
  echo "  저장되는 본문은 원문입니다 (로그인 후 페이지, 토큰이 든 JSON 포함 가능)."
  echo "  live-stop.sh가 기본으로 지웁니다. 남기려면 bash live-stop.sh --keep-bodies"
fi

cat <<'EOF'

사용법
  1. 브라우저 화면 탭(127.0.0.1:3000)에서 원하는 페이지까지 이동 (로그인 가능)
  2. mitmweb 탭(127.0.0.1:8081)에서 실시간 확인
       - 상단 검색창에 도메인 입력 (예: ~d example.com)
       - 요청 클릭 -> Request/Response 탭에서 헤더, 본문, JS 확인
  3. 파일로 남기기: bash snap.sh [도메인]   (값은 마스킹, JS는 포매팅)
  4. 끝내기      : bash live-stop.sh      (프로필과 민감한 원본 자동 삭제)
                   bash live-stop.sh --keep-bodies  (응답 본문만 out/kept/로 옮겨 남김)

주의: mitmweb 화면에는 비밀번호와 쿠키가 원문으로 보입니다. 화면 공유나 캡처에 주의하세요.
EOF
