#!/bin/bash
# 2번(브라우저) - 실습 A
URL="${TARGET_URL}"
HOST=$(echo "$URL" | sed -E 's#^https?://([^/:]+).*#\1#')
CA=/certs/mitmproxy-ca-cert.pem
CHROME=(chromium --headless=new --no-sandbox --disable-gpu --disable-quic
        --proxy-server=http://mitm-gw:8080 --virtual-time-budget=8000)

for i in $(seq 30); do [ -f "$CA" ] && break; sleep 1; done
[ -f "$CA" ] || { echo "mitm CA 인증서가 안 보임"; exit 1; }

echo "=== [A-1] mitm CA를 신뢰하지 않은 상태로 $URL 접속 ==="
"${CHROME[@]}" --dump-dom "$URL" > /out/page-untrusted.html 2>/dev/null
if grep -q "mitm-injected" /out/page-untrusted.html; then
  echo "결과: 페이지 로드됨 (예상과 다름)"
else
  echo "결과: 인증서 오류로 로드 실패 (Chrome 오류 페이지만 받음) -> 1번 혼자서는 TLS를 못 품"
fi

echo
echo "=== [A-2] mitm CA를 브라우저(NSS DB)에 '신뢰'로 등록 ==="
mkdir -p ~/.pki/nssdb
# A-1에서 Chromium이 이미 DB를 만들었으면 -N은 건너뜀 (기존 DB에 -N을 하면 비밀번호 입력 대기로 멈춤)
[ -f ~/.pki/nssdb/cert9.db ] || certutil -d sql:$HOME/.pki/nssdb -N --empty-password < /dev/null
certutil -d sql:$HOME/.pki/nssdb -A -t "C,," -n "lab-mitm-ca" -i "$CA" < /dev/null
certutil -d sql:$HOME/.pki/nssdb -L | grep lab-mitm-ca

echo
echo "=== [A-3] 같은 주소 재접속 ==="
"${CHROME[@]}" --dump-dom "$URL" > /out/page-trusted.html 2>/dev/null
echo "받은 DOM 크기: $(wc -c < /out/page-trusted.html) bytes"
if grep -q "mitm-injected" /out/page-trusted.html; then
  echo "결과: 1번이 HTML에 몰래 넣은 태그가 2번 브라우저 DOM에 존재 -> 보기 + 수정 모두 가능"
  grep -o '<div id="mitm-injected"[^<]*</div>' /out/page-trusted.html
else
  echo "결과: 주입 태그 없음 (대상 페이지에 </body>가 없거나 HTML이 아님)"
fi

echo
echo "=== [A-5] (방어) 2번 입장에서 MITM 탐지: $HOST 인증서 발급자 확인 ==="
ISSUER=$(echo | openssl s_client -proxy mitm-gw:8080 -connect "$HOST:443" -servername "$HOST" 2>/dev/null \
         | openssl x509 -noout -issuer 2>/dev/null)
echo "받은 인증서 $ISSUER"
echo "$ISSUER" > /out/issuer.txt
if echo "$ISSUER" | grep -qi mitmproxy; then
  echo "결과: 발급자가 실제 CA가 아니라 mitmproxy -> 중간자 존재 탐지 가능"
fi
