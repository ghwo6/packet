#!/bin/bash
# 실습 A + B를 연속 실행하고 결과 비교 리포트(out/report.md) 생성
# 사용법: bash run-all.sh [URL]   (기본: https://ghwo6.github.io/B01-01/)
cd "$(dirname "$0")"
source ./env-check.sh
URL="${1:-https://ghwo6.github.io/B01-01/}"
QUIET='^#|^ ?=>|Container|Network|Built|Building|build|^$'
mkdir -p out   # out/은 .gitignore 대상이라 새로 clone하면 없음. tee보다 먼저 만들어야 함

echo "########## 실습 A (mitmproxy) ##########"
bash run-lab-a.sh "$URL" 2>&1 | tee out/lab-a.log | grep -Ev "$QUIET"
echo
echo "########## 실습 B (SSLKEYLOGFILE) ##########"
bash run-lab-b.sh "$URL" 2>&1 | tee out/lab-b.log | grep -Ev "$QUIET"

# ---- 비교 리포트 ----
R=out/report.md
{
  echo "# 실습 결과 리포트"
  echo
  echo "- 대상: $URL"
  echo "- 실행 시각: $(date '+%Y-%m-%d %H:%M:%S')"
  echo
  echo "## 요약"
  echo
  echo "| 항목 | 실습 A (mitmproxy) | 실습 B (SSLKEYLOGFILE) |"
  echo "|---|---|---|"
  echo "| 1번 혼자일 때 | TLS 핸드셰이크 실패 (CA 미신뢰) | 도메인(SNI)만 보임, HTTP 요청 0건 |"
  echo "| 2번 협조 후 HTTP 요청 수 | $(wc -l < out/lab-a/requests.log) | $(grep -o '복호화된 HTTP 요청 수: [0-9]*' out/lab-b.log | tail -1 | grep -o '[0-9]*$') |"
  echo "| 추출된 JS 파일 수 | $(ls out/lab-a/js | wc -l) | $(ls out/lab-b/objects 2>/dev/null | grep -c '\.js') |"
  echo "| 응답 수정 (HTML 주입) | $(grep -q mitm-injected out/lab-a/page-trusted.html && echo '성공' || echo '실패') | 불가 (수동 관찰만) |"
  echo "| 2번이 본 인증서 발급자 | \`$(cat out/lab-a/issuer.txt 2>/dev/null)\` | \`$(cat out/lab-b/issuer.txt 2>/dev/null)\` |"
  echo
  echo "## JS 파일 교차 검증 (SHA-256 앞 16자리)"
  echo
  echo "실습 A가 저장한 JS마다, 실습 B가 복원한 파일 중 **내용(SHA-256)이 같은 파일**을 찾습니다."
  echo
  echo "| URL (실습 A) | SHA-256 | 실습 B에서 같은 내용의 파일 | 일치 |"
  echo "|---|---|---|---|"
  # 실습 B 객체 해시 목록 (전체 해시 <공백> 파일명)
  bhashes=$(cd out/lab-b/objects 2>/dev/null && sha256sum -- * 2>/dev/null | sed 's/ \*/  /')
  while IFS=$'\t' read -r name url; do
    a="out/lab-a/js/$name"
    [ -f "$a" ] || continue
    ha=$(sha256sum "$a" | cut -d' ' -f1)
    b=$(echo "$bhashes" | awk -v h="$ha" '$1==h {sub(/^[^ ]+  /,""); print; exit}')
    path=$(echo "$url" | sed -E 's#^https?://##')
    echo "| \`$path\` | ${ha:0:16} | $([ -n "$b" ] && echo "\`$b\`" || echo '-') | $([ -n "$b" ] && echo O || echo X) |"
  done < out/lab-a/js-index.tsv
  echo
  echo "## 산출물 위치"
  echo
  echo "- 실습 A: \`out/lab-a/\` (requests.log, js/, page-untrusted.html, page-trusted.html)"
  echo "- 실습 B: \`out/lab-b/\` (capture.pcap, sslkeys.log, objects/)"
  echo "- 읽기 좋게 포매팅한 JS: \`out/lab-a/js-pretty/\`, \`out/lab-b/js-pretty/\` (해시 비교는 원본 기준)"
  echo "- Wireshark에서 보기: capture.pcap 열기 → 편집 → 설정 → Protocols → TLS → (Pre)-Master-Secret log filename에 sslkeys.log 지정"
} > "$R"

echo
echo "########## 비교 리포트 ($R) ##########"
cat "$R"
