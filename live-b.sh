#!/bin/bash
# 대화형 실습 B 시작: 직접 서핑하는 동안 1번이 계속 캡처, 원하는 시점에 snap.sh로 복호화
#   브라우저 화면: http://127.0.0.1:3000
cd "$(dirname "$0")"
source ./env-check.sh
bash live-stop.sh --quiet                 # 이전 세션의 프로필과 민감한 원본 정리 (매번 새로 시작)
rm -rf out/live-b && mkdir -p out/live-b

echo "대화형 B 시작 중... (첫 실행은 브라우저 이미지 빌드로 몇 분 걸림)"
if ! UP=$(docker compose --profile live-b up -d --build live-keylog-gw live-browser-b 2>&1); then
  echo "시작 실패. 마지막 메시지:"; echo "$UP" | tail -15 | sed 's/^/  /'; exit 1
fi

for i in $(seq 120); do
  curl -s -o /dev/null --max-time 2 http://127.0.0.1:3000 && { echo "  브라우저 화면 준비됨: http://127.0.0.1:3000"; break; }
  sleep 1
done

cat <<'EOF'

사용법
  1. 브라우저 화면 탭(127.0.0.1:3000)에서 원하는 페이지까지 이동 (로그인 가능)
     그동안 1번은 out/live-b/capture.pcap에 계속 캡처하고,
     2번 브라우저는 out/live-b/sslkeys.log에 세션 키를 기록합니다.
  2. 원하는 페이지가 나오면: bash snap.sh [도메인]
     -> 지금까지의 캡처를 복호화해서 요청 목록, 인증 정보(마스킹), JS(포매팅) 생성
     여러 번 실행해도 됩니다. 매번 처음부터 지금까지를 다시 분석합니다.
  3. 끝내기: bash live-stop.sh   (캡처, 세션 키, 프로필 자동 삭제)
EOF
