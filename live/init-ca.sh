#!/bin/bash
# 컨테이너 시작 시(root, 브라우저 실행 전) 실행됨
# LAB_CA가 지정된 경우(실습 A)에만 mitmproxy CA를 브라우저 사용자(abc)의 NSS DB에 신뢰로 등록
# 호스트 PC의 인증서 저장소에는 아무 영향 없음
[ -n "$LAB_CA" ] || { echo "[lab] LAB_CA 없음: CA 등록 생략 (실습 B)"; exit 0; }

for i in $(seq 60); do [ -f "$LAB_CA" ] && break; sleep 1; done
[ -f "$LAB_CA" ] || { echo "[lab] CA 파일을 못 찾음: $LAB_CA"; exit 1; }

DB=/config/.pki/nssdb
mkdir -p "$DB"
[ -f "$DB/cert9.db" ] || certutil -d "sql:$DB" -N --empty-password < /dev/null
certutil -d "sql:$DB" -D -n lab-mitm-ca < /dev/null >/dev/null 2>&1   # 이전 등록 제거 (CA가 바뀌었을 수 있음)
certutil -d "sql:$DB" -A -t "C,," -n lab-mitm-ca -i "$LAB_CA" < /dev/null
chown -R abc:abc /config/.pki
echo "[lab] CA 등록 완료: $(certutil -d "sql:$DB" -L | grep lab-mitm-ca)"
