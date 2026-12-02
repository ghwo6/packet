#!/bin/bash
# 1번 쪽 분석 - 실습 B
P=/out/capture.pcap
K=/out/sslkeys.log
echo "캡처 패킷 수: $(tshark -r $P 2>/dev/null | wc -l)"

echo
echo "=== [B-2] 키 없이 분석 (1번 혼자) ==="
echo "- 보이는 도메인(SNI):"
tshark -r $P -Y tls.handshake.extensions_server_name -T fields \
  -e tls.handshake.extensions_server_name 2>/dev/null | sort -u | sed 's/^/    /'
echo "- 복호화된 HTTP 요청 수: $(tshark -r $P -Y 'http2.headers.path or http.request' 2>/dev/null | wc -l)"

echo
echo "=== [B-3] 2번이 준 세션 키로 복호화 ==="
OPT=(-o "tls.keylog_file:$K")
echo "- 복호화된 HTTP 요청 수: $(tshark -r $P "${OPT[@]}" -Y 'http2.headers.path or http.request' 2>/dev/null | wc -l)"
echo "- 요청 목록 (authority + path):"
tshark -r $P "${OPT[@]}" -Y 'http2.headers.path' -T fields \
  -e http2.headers.authority -e http2.headers.path 2>/dev/null \
  | awk -F'\t' '{n=split($1,a,",");split($2,b,","); for(i=1;i<=length(b);i++) print "    " a[i] b[i]}' | sort -u | head -40

rm -rf /out/objects && mkdir -p /out/objects
tshark -r $P "${OPT[@]}" -q --export-objects http,/out/objects >/dev/null 2>&1
echo
echo "- 추출된 객체 파일 수: $(ls /out/objects | wc -l)"
echo "- 그중 JS 파일:"
for f in /out/objects/*; do
  [ -f "$f" ] || continue
  if file -b "$f" | grep -qi javascript || [[ "$f" == *.js* ]]; then
    echo "    $(basename "$f") ($(wc -c < "$f") bytes)"
  fi
done | head -20
