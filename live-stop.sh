#!/bin/bash
# 대화형 모드 종료
#  1) 컨테이너 + 브라우저 프로필(익명 볼륨: 쿠키 DB, 저장된 비밀번호, 방문 기록) 삭제
#  2) 원문 파일 삭제
#     - 항상 삭제: out/live-b/capture.pcap, out/live-b/sslkeys.log  (--keep-bodies를 써도 삭제)
#     - 기본 삭제: out/live-b/objects/, out/live-a/bodies/, bodies-index.tsv
#       --keep-bodies(= --keep-objects)면 삭제하지 않고 out/kept/<모드>-<시각>/으로 옮겨 남김
#       (out/live-*는 다음 세션 시작 때 통째로 지워지므로, 남기는 파일은 밖으로 옮긴다)
#  남는 것: 마스킹된 requests.log, auth.log, js/, js-pretty/, js-index.tsv
# 사용법: bash live-stop.sh [--keep-bodies | --keep-objects] [--quiet]
cd "$(dirname "$0")"
source ./env-check.sh
QUIET=0; KEEP=0
for a in "$@"; do
  case "$a" in
    --quiet) QUIET=1 ;;
    --keep-bodies|--keep-objects) KEEP=1 ;;
    *) echo "알 수 없는 옵션: $a  (사용법: bash live-stop.sh [--keep-bodies] [--quiet])"; exit 1 ;;
  esac
done

# 대화형 B를 남길 때: 캡처를 지우기 전에 끝까지 한 번 더 분석해서 objects/를 최신으로 만든다
if [ $KEEP = 1 ] && docker ps --format '{{.Names}}' | grep -q '^packet-live-keylog-gw-' && [ -s out/live-b/capture.pcap ]; then
  echo "응답 본문을 남기기 전에 지금까지의 캡처를 마지막으로 분석합니다..."
  if ! AN=$(docker compose --profile live-b run --rm -T --build live-analyze 2>&1); then
    echo "  분석 실패 (이전 snap.sh 결과가 있으면 그것을 남김). 마지막 메시지:"; echo "$AN" | tail -5 | sed 's/^/    /'
  else
    echo "$AN" | grep -E '^(캡처 패킷|복호화된 요청)' | sed 's/^/  /'
  fi
fi

docker compose --profile live-a --profile live-b down -v >/dev/null 2>&1

kept=()
if [ $KEEP = 1 ]; then
  STAMP=$(date +%Y%m%d-%H%M%S)
  keep_move() {   # $1=원본 경로, $2=모드 이름
    [ -e "$1" ] || return 0
    local dst="out/kept/$2-$STAMP"
    mkdir -p "$dst" && mv "$1" "$dst/" && kept+=("$dst/$(basename "$1")")
  }
  keep_move out/live-a/bodies live-a
  keep_move out/live-a/bodies-index.tsv live-a
  keep_move out/live-b/objects live-b
fi

deleted=()
for p in out/live-b/capture.pcap out/live-b/sslkeys.log \
         out/live-b/objects out/live-a/bodies out/live-a/bodies-index.tsv out/live-a/flows.mitm; do
  if [ -e "$p" ]; then rm -rf "$p" && deleted+=("$p"); fi
done

[ $QUIET = 1 ] && exit 0
echo "대화형 모드 종료: 컨테이너와 브라우저 프로필(쿠키, 저장된 비밀번호, 방문 기록) 삭제됨"
if [ ${#deleted[@]} -gt 0 ]; then
  echo "민감한 원본 삭제:"; printf '    %s\n' "${deleted[@]}"
else
  echo "삭제할 민감한 원본 없음"
fi
if [ ${#kept[@]} -gt 0 ]; then
  echo "남긴 응답 본문 (원문, 민감할 수 있음):"; printf '    %s\n' "${kept[@]}"
  echo "  다 봤으면 지우세요: rm -rf out/kept"
elif [ $KEEP = 1 ]; then
  echo "남길 응답 본문이 없었음 (live-a는 --save-bodies로 시작해야 하고, live-b는 HTTPS 요청이 있어야 함)"
fi
echo "남은 결과 (값은 마스킹됨. requests.log는 방문 기록):"
for d in out/live-a out/live-b; do
  [ -d "$d" ] && ls -1 "$d" 2>/dev/null | sed "s|^|    $d/|"
done
echo "참고: 일반 삭제라 디스크에서 복구 도구로 되살릴 가능성은 있음. docs/SENSITIVE-DATA.md 참고"
