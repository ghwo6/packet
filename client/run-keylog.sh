#!/bin/bash
# 2번(브라우저) - 실습 B. SSLKEYLOGFILE 환경변수로 세션 키를 공유 볼륨에 기록
URL="${TARGET_URL}"
HOST=$(echo "$URL" | sed -E 's#^https?://([^/:]+).*#\1#')
sleep 2   # tcpdump 시작 대기
rm -f "$SSLKEYLOGFILE"
echo "=== [B-1] SSLKEYLOGFILE=$SSLKEYLOGFILE 로 $URL 접속 ==="
chromium --headless=new --no-sandbox --disable-gpu --disable-quic \
  --virtual-time-budget=8000 --dump-dom "$URL" > /out/page.html 2>/dev/null
echo "받은 DOM 크기: $(wc -c < /out/page.html) bytes"
echo "기록된 세션 키 줄 수: $(wc -l < "$SSLKEYLOGFILE" 2>/dev/null || echo 0)"
echo "키 파일 예시 (앞부분만):"
head -3 "$SSLKEYLOGFILE" 2>/dev/null | cut -c1-90

echo
echo "=== [B-1b] (비교) 2번이 받은 $HOST 인증서 발급자 ==="
ISSUER=$(echo | SSLKEYLOGFILE= openssl s_client -connect "$HOST:443" -servername "$HOST" 2>/dev/null \
         | openssl x509 -noout -issuer 2>/dev/null)
echo "받은 인증서 $ISSUER"
echo "$ISSUER" > /out/issuer.txt
echo "결과: 실제 CA 발급 인증서 그대로 -> 2번 입장에서는 감청 여부를 알 수 없음"
sleep 2
