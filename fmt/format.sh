#!/bin/sh
# 압축(minify)된 JS를 Prettier로 읽기 좋게 포매팅
# 사용법: format.sh <원본 폴더> <출력 폴더>
# - 원본은 건드리지 않음 (리포트의 SHA-256 비교에 원본 바이트가 필요)
# - 이름에 ".js"가 들어간 파일만 대상 (실습 B의 objects/에는 이미지 등도 섞여 있음)
# - 파싱에 실패하면 원본을 그대로 복사하고 표시
SRC="$1"
DST="$2"
[ -d "$SRC" ] || { echo "포매팅: $SRC 없음, 건너뜀"; exit 0; }
rm -rf "$DST" && mkdir -p "$DST"

ok=0; fail=0
for f in "$SRC"/*; do
  [ -f "$f" ] || continue
  name=$(basename "$f")
  case "$name" in *.js*) ;; *) continue ;; esac
  out="$DST/${name%%\%3f*}"            # 실습 B의 '%3f쿼리' 꼬리 제거
  out="${out%%_token_*}"               # 실습 A의 '_token_...' 꼬리 제거
  case "$out" in *.js) ;; *) out="$out.js" ;; esac
  [ -e "$out" ] && out="${out%.js}-$(md5sum "$f" | cut -c1-6).js"   # 이름 충돌 방지

  if prettier --parser babel --print-width 100 < "$f" > "$out" 2>/dev/null; then
    ok=$((ok + 1))
    echo "    $(basename "$out"): $(wc -l < "$f")줄 -> $(wc -l < "$out")줄"
  else
    cp "$f" "$out"; fail=$((fail + 1))
    echo "    $(basename "$out"): 파싱 실패, 원본 복사"
  fi
done
echo "포매팅 완료: 성공 $ok, 실패 $fail -> $DST"
