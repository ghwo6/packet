# `packet` 대화형 모드(`live-a` / `live-b`) 응답 본문 저장 기능 검토 및 테스트 결과

- 검토 일시: 2026-12-03
- 대상 저장소: `c:\tastks_ghwo6\packet` (커밋 `4fbebda`)
- 요약: 핵심 기능(옵트인 본문 저장, 도메인·타입·용량 필터, `--keep-bodies` 시 `out/kept/` 안전 이동, `capture.pcap`/`sslkeys.log` 항상 삭제, 마스킹 유지)은 모두 정상 동작함. 다만 `gw/live-analyze.sh`에 확실한 중복 출력 버그 1건과 `mitm/live.py`에 사소한 엣지 케이스 2건이 확인됨.

---

## 1. 실제 실행 테스트 결과 (통과)

가짜 테스트 값(`FAKESID-abcdef`, `FAKEPASS-1234`, `FAKETOKEN-999`)만 사용해 검증함.

### 대화형 A (`live-a`)
- 실행:
  ```bash
  bash live-a.sh --save-bodies --save-domain=postman-echo.com --save-types=application/json
  ```
- 테스트 요청:
  1. `https://postman-echo.com/post?token=FAKETOKEN-999&page=1` (`Cookie: SID=FAKESID-abcdef`, `username=demo&password=FAKEPASS-1234`)
  2. `https://example.com/` (필터 제외 대상)
- 결과:
  - `out/live-a/bodies/`에 `00001_postman-echo.com_post.json` (479B) 1건만 저장되고, `example.com` HTML은 정상 제외됨.
  - `bodies-index.tsv`의 URL 쿼리(`token=***(13)`) 마스킹 정상.
  - `requests.log`, `auth.log`, `bodies-index.tsv`에서 `FAKE(SID|PASS|TOKEN)` 원문 **0건**.
  - `bash live-stop.sh --keep-bodies` 실행 시 `out/kept/live-a-20261203-031348/`로 `bodies/`, `bodies-index.tsv` 이동 및 `out/live-a/` 원본 삭제 정상.

### 대화형 B (`live-b`)
- 실행: `bash live-b.sh` → `SSLKEYLOGFILE=/out/sslkeys.log`로 동일 가짜 요청 전송 → `snap.sh` 없이 바로 `bash live-stop.sh --keep-bodies` 실행
- 결과:
  - `live-stop.sh`가 컨테이너 종료 직전에 `live-analyze`를 자동 실행해 최신 `objects/`를 생성한 뒤 `out/kept/live-b-20261203-031523/objects/`로 이동함.
  - `out/live-b/capture.pcap`과 `out/live-b/sslkeys.log`는 `--keep-bodies`를 써도 정상 삭제됨.
  - `requests.log`, `auth.log`에서 `FAKE(SID|PASS|TOKEN)` 원문 **0건**.
  - 종료 후 `packet-live` 컨테이너 잔여 **0개**.

---

## 2. 발견한 버그 및 개선점

### ① [버그 - 확실] `gw/live-analyze.sh` 113~129행 중복 코드
- 위치: [gw/live-analyze.sh](file:///c:/tastks_ghwo6/packet/gw/live-analyze.sh#L113-L129)
- 원인: `auth.log` 생성 `awk` 블록의 90~112행에서 이미 출력한 뒤, 113~129행에 이전 버전의 코드가 지워지지 않고 남아 있음.
- 증상: `out/live-b/auth.log`에 모든 항목이 두 번씩 중복 출력되며, 두 번째 줄의 URL 자리에 `90,0,1,1` 같은 TCP/스트림 번호가 찍힘. (마스킹은 유지되어 원문 유출은 없음)
  ```text
  +   12.9s postman-echo.com/post?token=***(13)&page=1
    요청 Cookie: SID=***(14)
    폼: username=(4자), password=***(13)
  +   12.9s 90,0,1,1          <-- 113~129행 중복 코드 때문에 추가로 찍힘
    ...
  ```
- 수정 방법: `gw/live-analyze.sh`의 113~129행 삭제.

### ② [사소한 버그] `mitm/live.py` 132행 Content-Type 정규화 누락
- 위치: [mitm/live.py](file:///c:/tastks_ghwo6/packet/mitm/live.py#L132)
- 원인: `ct = resp.headers.get("content-type", "").split(";")[0]`에 `.strip().lower()`가 없음.
- 영향: 서버가 대문자(`Text/HTML`)나 공백이 포함된 `Content-Type` 헤더를 보내면, 소문자로 저장된 `SAVE_TYPES` 필터나 `EXT` 확장자 매핑과 일치하지 않을 수 있음.
- 수정 방법: `.strip().lower()` 추가.

### ③ [사소한 버그] `mitm/live.py` 136행 `resp.content` 예외 처리 위치
- 위치: [mitm/live.py](file:///c:/tastks_ghwo6/packet/mitm/live.py#L136)
- 원인: `save_body()`(111~114행)에서는 압축 해제 실패(`ValueError`) 시 `raw_content`로 폴백하도록 방어했으나, 그보다 먼저 실행되는 136행 `len(resp.content or b'')`에는 예외 처리가 없음.
- 영향: 압축이 깨진 응답이 오면 136행에서 `ValueError`로 `response()` 자체가 중단되어 로그 기록과 `save_body()`가 모두 건너뛰어짐.
- 수정 방법: `response()` 초반에 안전하게 본문 바이트를 가져오는 헬퍼를 두고 136행과 `save_body()`에서 공용 사용.

---

## 3. 참고 사항
- `mitm/live.py` 121~122행: URL 경로가 이미 `.json` 등으로 끝나면 `00001_host_path.json.json`처럼 확장자가 두 번 붙을 수 있음 (기능상 문제는 없음).
- `live-b`의 `out/kept/.../objects/`: `tshark --export-objects` 특성상 파일명 자체에 URL 쿼리가 그대로 포함됨(예: `post%3ftoken=FAKETOKEN-999&page=1`). 원문 폴더이므로 예상된 동작이지만 파일 목록 공유 시 주의 필요.
- 테스트로 생성된 `c:\tastks_ghwo6\packet\out\kept\` 폴더는 확인 후 `rm -rf out/kept`로 정리하면 됨.
