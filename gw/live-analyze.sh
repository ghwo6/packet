#!/bin/bash
# 대화형 실습 B: 지금까지 캡처된 패킷을 2번이 준 세션 키로 복호화해서 '마스킹된' 요약을 만든다
# 출력 (/out = out/live-b)
#   requests.log : 요청 목록 (URL 쿼리의 민감한 값은 가림)
#   auth.log     : 쿠키, Authorization, Set-Cookie, 폼, JSON 토큰 (값은 모두 가림)
#   js/          : 복원한 JS 원본 (포매팅은 js-fmt가 js-pretty/로)
#   objects/     : 복원한 응답 원본 전체 (로그인 후 페이지 포함 -> 민감. live-stop 때 삭제)
P=/out/capture.pcap
K=/out/sslkeys.log
[ -s "$P" ] || { echo "캡처 파일이 없거나 비어 있음: $P"; exit 1; }
[ -s "$K" ] || echo "경고: 세션 키 파일이 비어 있음 -> 복호화 불가 (브라우저가 SSLKEYLOGFILE을 못 받았을 수 있음)"
O=(-r "$P" -o "tls.keylog_file:$K")
SENS='pass|pwd|token|secret|session|sess|sid|auth|otp|code|key|csrf|xsrf|jwt|cred|signature|sig$|ticket'

# awk 공용 함수: 마스킹
AWK_LIB='
function m(v) { return "***(" length(v) ")" }
function trim(s) { sub(/^[ \t]+/, "", s); sub(/[ \t]+$/, "", s); return s }
function mq(u,   p, n, i, a, k, v, out) {             # URL 쿼리에서 민감한 키의 값만 가림
  p = index(u, "?"); if (!p) return u
  n = split(substr(u, p + 1), a, "&"); out = substr(u, 1, p)
  for (i = 1; i <= n; i++) {
    k = a[i]; v = ""
    if (index(a[i], "=")) { k = substr(a[i], 1, index(a[i], "=") - 1); v = substr(a[i], index(a[i], "=") + 1) }
    out = out (i > 1 ? "&" : "") (tolower(k) ~ S ? k "=" m(v) : a[i])
  }
  return out
}
function cookies(s,   n, i, a, c, out) {                # Cookie: 모든 값을 가림
  n = split(s, a, /[;,]/); out = ""
  for (i = 1; i <= n; i++) { c = trim(a[i]); if (index(c, "=")) out = out (out ? "; " : "") substr(c, 1, index(c, "=") - 1) "=" m(substr(c, index(c, "=") + 1)) }
  return out
}
function setcookies(s,   n, i, a, c, v, out) {          # Set-Cookie: 이름만 남기고 값은 가림 (Expires의 쉼표는 건너뜀)
  n = split(s, a, ","); out = ""
  for (i = 1; i <= n; i++) {
    c = trim(a[i]); if (c !~ /^[A-Za-z0-9_.!#$%&*+^`|~-]+=/) continue
    v = substr(c, index(c, "=") + 1); sub(/;.*/, "", v)
    out = out (out ? ", " : "") substr(c, 1, index(c, "=") - 1) "=" m(v)
  }
  return out
}
function auths(s,   n, i, a, c, sp, out) {
  n = split(s, a, ","); out = ""
  for (i = 1; i <= n; i++) { c = trim(a[i]); sp = index(c, " "); out = out (out ? ", " : "") (sp ? substr(c, 1, sp - 1) " " m(substr(c, sp + 1)) : m(c)) }
  return out
}
'

# 1) 요청 목록
tshark "${O[@]}" -Y 'http2.headers.method or http.request' -T fields -E separator=/t \
  -e frame.time_relative -e http2.headers.method -e http2.headers.authority -e http2.headers.path \
  -e http.request.method -e http.host -e http.request.uri 2>/dev/null \
| awk -F'\t' -v S="$SENS" "$AWK_LIB"'
{
  t = sprintf("+%7.1fs", $1)
  n = split($2, mm, ","); split($3, aa, ","); split($4, pp, ",")
  for (i = 1; i <= n; i++) printf "%s %-6s https://%s%s\n", t, mm[i], aa[i], mq(pp[i])
  if ($5 != "") printf "%s %-6s http://%s%s\n", t, $5, $6, mq($7)
}' > /out/requests.log

# 2) 인증 관련 정보 (값은 전부 가림)
#    HTTP/2 응답과 본문(DATA) 프레임에는 도메인/경로가 없으므로,
#    요청 헤더를 볼 때 (TCP 연결 번호, 스트림 번호) -> URL 을 기억해 두었다가 짝지어 표시한다.
#    필드 번호: $1 시각 $2 tcp.stream $3 streamid $4 method $5 authority $6 path
#               $7 cookie $8 authorization $9 set_cookie (HTTP/2)
#               $10 host $11 uri $12 cookie $13 authorization $14 set_cookie (HTTP/1.1)
#               $15 폼 키 $16 폼 값 $17 JSON
tshark "${O[@]}" \
  -Y 'http2.headers.method or http.request or http2.headers.cookie or http2.headers.authorization or http2.headers.set_cookie or http.cookie or http.authorization or http.set_cookie or urlencoded-form or json.member_with_value' \
  -T fields -E separator=/t \
  -e frame.time_relative -e tcp.stream -e http2.streamid \
  -e http2.headers.method -e http2.headers.authority -e http2.headers.path \
  -e http2.headers.cookie -e http2.headers.authorization -e http2.headers.set_cookie \
  -e http.host -e http.request.uri -e http.cookie -e http.authorization -e http.set_cookie \
  -e urlencoded-form.key -e urlencoded-form.value -e json.member_with_value 2>/dev/null \
| awk -F'\t' -v S="$SENS" "$AWK_LIB"'
{
  # 요청 헤더면 (연결, 스트림) -> URL 기억
  ns = split($3, sid, ",")
  if ($4 != "") {
    nm = split($4, mm, ","); split($5, aa, ","); split($6, pp, ",")
    for (i = 1; i <= nm; i++) {
      s = (ns == nm ? sid[i] : sid[ns])                 # 개수가 맞으면 짝지어, 아니면 마지막 스트림
      url[$2 ":" s] = aa[i] mq(pp[i])
    }
  }
  if ($11 != "") url[$2 ":h1"] = $10 mq($11)

  out = ""
  ck = $7 ($12 != "" ? "," $12 : ""); if (ck != "") out = out "  요청 Cookie: " cookies(ck) "\n"
  au = $8 ($13 != "" ? "," $13 : ""); if (au != "") out = out "  요청 Authorization: " auths(au) "\n"
  sc = $9 ($14 != "" ? "," $14 : ""); if (sc != "") { s = setcookies(sc); if (s != "") out = out "  응답 Set-Cookie: " s "\n" }
  if ($15 != "") {
    n = split($15, kk, ","); split($16, vv, ","); f = ""
    for (i = 1; i <= n; i++) f = f (f ? ", " : "") kk[i] "=" (tolower(kk[i]) ~ S ? m(vv[i]) : "(" length(vv[i]) "자)")
    out = out "  폼: " f "\n"
  }
  if ($17 != "") {
    n = split($17, jj, ","); f = ""
    for (i = 1; i <= n; i++) { c = index(jj[i], ":"); if (!c) continue; k = substr(jj[i], 1, c - 1)
      if (tolower(k) ~ S) f = f (f ? ", " : "") k "=" m(substr(jj[i], c + 1)) }
    if (f != "") out = out "  JSON(민감 키만): " f "\n"
  }
  if (out == "") next

  # 어느 URL인지: 이 프레임의 요청 -> 같은 (연결, 스트림)의 요청 -> 같은 연결의 HTTP/1.1 요청
  where = ""
  for (i = ns; i >= 1 && where == ""; i--) if (($2 ":" sid[i]) in url) where = url[$2 ":" sid[i]]
  if (where == "" && ($2 ":h1") in url) where = url[$2 ":h1"]
  if (where == "") where = "(요청을 찾지 못함: 연결 " $2 ")"
  printf "+%7.1fs %s\n%s", $1, where, out
  ck = $4 ($9 != "" ? "," $9 : "");  if (ck != "") out = out "  요청 Cookie: " cookies(ck) "\n"
  au = $5 ($10 != "" ? "," $10 : ""); if (au != "") out = out "  요청 Authorization: " auths(au) "\n"
  sc = $6 ($11 != "" ? "," $11 : ""); if (sc != "") { s = setcookies(sc); if (s != "") out = out "  응답 Set-Cookie: " s "\n" }
  if ($12 != "") {
    n = split($12, kk, ","); split($13, vv, ","); f = ""
    for (i = 1; i <= n; i++) f = f (f ? ", " : "") kk[i] "=" (tolower(kk[i]) ~ S ? m(vv[i]) : "(" length(vv[i]) "자)")
    out = out "  폼: " f "\n"
  }
  if ($14 != "") {
    n = split($14, jj, ","); f = ""
    for (i = 1; i <= n; i++) { c = index(jj[i], ":"); if (!c) continue; k = substr(jj[i], 1, c - 1)
      if (tolower(k) ~ S) f = f (f ? ", " : "") k "=" m(substr(jj[i], c + 1)) }
    if (f != "") out = out "  JSON(민감 키만): " f "\n"
  }
  if (out == "") next
  where = ($2 != "" ? $2 mq($3) : $7 mq($8))
  printf "+%7.1fs %s\n%s", $1, where, out
}' > /out/auth.log

# 3) 응답 원본 복원 + JS만 따로
rm -rf /out/objects /out/js && mkdir -p /out/objects /out/js
tshark "${O[@]}" -q --export-objects http,/out/objects >/dev/null 2>&1
for f in /out/objects/*; do case "$(basename "$f")" in *.js*) cp "$f" /out/js/ ;; esac; done

echo "캡처 패킷: $(tshark -r "$P" 2>/dev/null | wc -l), 세션 키: $(wc -l < "$K" 2>/dev/null || echo 0)줄"
echo "복호화된 요청: $(wc -l < /out/requests.log), 인증 관련 항목: $(grep -c '^+' /out/auth.log), JS: $(ls /out/js | wc -l)개"
