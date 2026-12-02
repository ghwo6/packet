# 비밀번호와 쿠키는 어디에 남는가

대화형 모드(`live-a.sh`, `live-b.sh`)에서 **실제 계정으로 로그인하면** 비밀번호, 쿠키, 토큰이 아래 위치에 남습니다.
이 문서는 "어디에, 어떤 형태로, 언제까지" 남는지 정리합니다.

> 한 줄 요약
> - **원문**이 남는 곳: mitmweb 화면, `capture.pcap` + `sslkeys.log`, `objects/`, 브라우저 프로필
> - `bash live-stop.sh`를 실행하면 위 원문은 **자동 삭제**됩니다.
> - **남는 것**: 값이 `***(길이)`로 가려진 `requests.log`, `auth.log`, 그리고 JS 파일
> - 단, **`requests.log`는 그 자체로 방문 기록**입니다. 비밀 값은 가려져도 어느 사이트의 어떤 페이지를 봤는지는 남습니다 (5장 끝)

---

## 1. 대화형 A (mitmproxy)

| 위치 | 담긴 것 | 형태 | 언제 사라지나 |
|---|---|---|---|
| **mitmweb 화면** (`127.0.0.1:8081`) | 모든 요청과 응답의 헤더, 본문. 로그인 폼의 비밀번호, 쿠키, 토큰 | **원문** (메모리) | `live-stop.sh` (컨테이너 삭제) |
| mitm-gw 컨테이너 로그 | 요청 URL | URL 원문 (쿼리 포함) | `live-stop.sh` |
| `out/live-a/requests.log` | 요청 한 줄 요약 = **방문 기록** (도메인, 경로, 분석 도구가 보낸 페이지 제목) | URL 쿼리의 민감한 키(`token`, `session`, `key` 등) 값만 **가림**. 경로와 나머지 쿼리는 원문 | **남음** (`live-stop.sh`가 지우지 않음) |
| `out/live-a/auth.log` | 쿠키, Authorization, Set-Cookie, 로그인 폼/JSON | 값은 **모두 가림**. 키 이름과 길이만 | 남음 |
| `out/live-a/js/`, `js-pretty/` | JS 파일 원본과 포매팅본 | 원문 | 남음 |
| `out/live-a/bodies/` (**선택**, `--save-bodies`일 때만) | 응답 본문 원본: HTML, 이미지, JSON, 문서 등. 로그인 후 페이지, 토큰이 든 JSON, 개인정보 화면 포함 가능 | **원문** | `live-stop.sh` (`--keep-bodies`면 `out/kept/`로 옮겨 남음) |
| `out/live-a/bodies-index.tsv` (선택) | 파일명, Content-Type, 크기, URL | URL 쿼리의 민감한 값만 가림 (= 방문 기록) | `bodies/`와 같음 |
| 브라우저 프로필 (컨테이너의 `/config`) | 쿠키 DB, 저장한 비밀번호, 방문 기록, 캐시 | 원문에 가까움 (아래 4장) | `live-stop.sh` (볼륨 삭제) |

mitmweb 화면은 **암호를 묻지 않습니다.** `127.0.0.1`에만 열려 있지만, 같은 PC의 다른 프로그램이나 사용자는 접속할 수 있습니다.

## 2. 대화형 B (SSLKEYLOGFILE)

| 위치 | 담긴 것 | 형태 | 언제 사라지나 |
|---|---|---|---|
| `out/live-b/capture.pcap` | 모든 패킷 | 암호화됨. **단, 아래 키 파일과 함께 있으면 전부 복호화 가능** | `live-stop.sh` |
| `out/live-b/sslkeys.log` | TLS 세션 키 | 원문. 이 파일이 있으면 pcap을 풀 수 있음 | `live-stop.sh` |
| `out/live-b/objects/` | 복원한 응답 본문 전체 (로그인 후 페이지, API 응답) | **원문** | `live-stop.sh` (`--keep-objects`면 `out/kept/`로 옮겨 남음) |
| `out/live-b/requests.log` | 요청 목록 = **방문 기록** | 쿼리의 민감한 값만 **가림**. 경로와 나머지 쿼리는 원문 | **남음** (`live-stop.sh`가 지우지 않음) |
| `out/live-b/auth.log` | 쿠키, Authorization, Set-Cookie, 폼, JSON 토큰 | 값은 **모두 가림** | 남음 |
| `out/live-b/js/`, `js-pretty/` | JS 파일 | 원문 | 남음 |
| 브라우저 프로필 | 1장과 같음 | | `live-stop.sh` |

`snap.sh`는 매번 `capture.pcap` 전체를 처음부터 다시 분석합니다. 그래서 `live-stop.sh` 전까지는 원문이 계속 디스크에 있습니다.

## 2-1. 응답 본문을 남기는 옵션 (선택)

기본 동작에서는 응답 본문 원문이 **세션이 끝나면 남지 않습니다.** 원할 때만 아래 옵션으로 남깁니다.

| 옵션 | 효과 | 원문 위치 |
|---|---|---|
| `bash live-a.sh --save-bodies [--save-domain=...] [--save-types=...]` | 대화형 A가 응답 본문을 저장하기 시작 | `out/live-a/bodies/` |
| `bash live-stop.sh --keep-bodies` (= `--keep-objects`) | 종료할 때 `bodies/`, `objects/`를 지우지 않고 옮김 | `out/kept/<모드>-<시각>/` |

- **`--keep-bodies`를 써도 `capture.pcap`과 `sslkeys.log`는 항상 삭제됩니다.** 캡처 전체(요청 본문의 비밀번호, 쿠키 포함)를 다시 풀 수 있는 열쇠라서 남기지 않습니다.
- 남긴 본문은 **요청**이 아니라 **응답**입니다. 그래도 서버가 요청 내용을 되돌려 주는 경우(에코 API, 오류 페이지, "입력하신 이메일" 같은 화면)에는 입력값이 응답에 들어 있을 수 있습니다. 검증 때도 에코 API(postman-echo)의 응답 본문에 가짜 비밀번호가 그대로 들어 있었습니다.
- `out/kept/`는 다음 세션이 시작돼도 **지워지지 않습니다.** 다 봤으면 직접 지웁니다: `rm -rf out/kept`
- 대화형 B는 `--keep-objects`로 종료할 때 캡처를 마지막으로 한 번 더 분석합니다. 그래서 `snap.sh`를 실행하지 않았어도 종료 시점까지의 본문이 남습니다.
- `--save-domain` 없이 `--save-bodies`를 켜면 광고, 추적 업체와 브라우저 자체 통신의 응답까지 모두 저장됩니다. 보려는 사이트만 지정하세요.

## 3. 자동 실습 (`run-all.sh`)

로그인을 하지 않으므로 사용자 비밀번호는 없습니다. 다만 브라우저가 스스로 보내는 쿠키(Google 등)와 아래 비밀 파일은 남습니다.

| 위치 | 담긴 것 |
|---|---|
| `out/certs/mitmproxy-ca.pem`, `.p12` | **mitmproxy CA 개인키.** 이 CA를 신뢰하는 기기의 HTTPS를 위장할 수 있음. 자동, 대화형 A가 함께 씀 |
| `out/lab-b/sslkeys.log` + `capture.pcap` | 자동 실습 B의 세션 키와 캡처 |
| `out/lab-b/objects/` | 복원한 응답 |

자동 실습 결과는 `live-stop.sh`가 지우지 않습니다. 다음 실행 때 덮어쓰거나, 직접 `rm -rf out/lab-a out/lab-b`로 지웁니다.

## 4. 브라우저 프로필은 왜 원문에 가까운가

컨테이너의 Chromium은 `--password-store=basic`으로 실행됩니다. GNOME 키링 같은 OS 비밀 저장소가 없어서, 쿠키와 저장된 비밀번호를 **Chromium 소스에 고정된 키**로만 암호화합니다.
즉, 프로필 파일(`Cookies`, `Login Data`)만 있으면 누구나 풀 수 있습니다. 그래서 이 프로젝트는 프로필을 익명 볼륨에 두고, `live-stop.sh`의 `docker compose down -v`로 매번 삭제합니다.

## 5. 가림(마스킹) 규칙

| 대상 | 규칙 | 예 |
|---|---|---|
| Cookie | 이름과 관계없이 **모든 값** | `SID=***(14); theme=***(4)` |
| Set-Cookie | 모든 값. 속성(Path, Expires 등)은 그대로 | `session=***(14); Path=/` |
| Authorization | 방식만 남기고 값 | `Bearer ***(16)` |
| 폼, JSON 본문 | 키 이름이 민감하면 값을 가리고, 아니면 **길이만** | `username=(4자), password=***(13)` |
| URL 쿼리 | 키 이름이 민감한 것만 | `?access_token=***(9)&page=2` |

민감한 키 이름(대소문자 무시): `pass, pwd, token, secret, session, sess, sid, auth, otp, code, key, csrf, xsrf, jwt, cred, signature, sig, ticket`

**가리지 못하는 것**
- URL **경로** 안의 토큰 (예: `/reset/8f3a...`, `/invite/abc123`)
- 위 목록에 없는 이름의 비밀 값 (예: `pw`, `userPw`, `mbrPw`, `pin`, `answer`). 한국 사이트는 `...Pw` 이름을 자주 씀. 본문(폼, JSON)에서는 이런 키도 값 대신 길이만 기록되지만, **URL 쿼리**에 오면 값이 그대로 남음
- JS 파일 안에 서버가 넣어 둔 사용자 정보 (드묾)
- 사용자 이름과 이메일 값 자체는 길이만 보이지만, **URL 쿼리**에 들어 있으면 그대로 보임

**마스킹과 별개로: `requests.log`는 방문 기록입니다**

마스킹은 비밀번호, 쿠키, 토큰 같은 **인증 값**을 가리는 것이지, **무엇을 봤는지**를 가리지는 않습니다. `requests.log`에는 이런 것이 원문으로 남습니다.

| 남는 것 | 예 (2026-12-03 실제 세션 집계에서 확인한 종류) |
|---|---|
| 방문한 도메인과 페이지 경로 | 서점 사이트의 상품, 이북 페이지 경로 |
| 분석 도구가 보낸 페이지 정보 | Google Analytics 요청 쿼리에 **페이지 제목, 전체 URL, 회원 여부(`is_member=N`)** 가 들어 있음 |
| 검색어 | 사이트 검색이나 분석 도구 쿼리에 검색어가 실리는 경우 |
| 광고, 추적 업체 목록 | 그 세션에서는 163개 도메인 중 광고, 추적 추정 77개 |

그래서 `requests.log`는 **브라우저 방문 기록과 같은 수준으로** 다뤄야 합니다. `live-stop.sh`는 학습 결과로 남기려고 이 파일을 지우지 않습니다. 남기기 싫으면 직접 지웁니다 (7장).
`auth.log`도 값은 가려져 있지만 어느 URL에서 쿠키, 로그인 요청이 오갔는지는 남습니다.

## 6. 프로젝트 밖에 남을 수 있는 곳

| 위치 | 설명 | 대응 |
|---|---|---|
| Windows 클립보드 기록 (`Win + V`) | 비밀번호를 붙여넣기로 입력하면 기록에 남음 | 기록에서 해당 항목 삭제 |
| Docker Desktop 가상 디스크 | 삭제한 볼륨의 블록이 바로 지워지지는 않음 | 민감하면 Docker Desktop → Troubleshoot → Clean / Purge data |
| 지운 파일의 디스크 흔적 | `rm`은 안전 삭제가 아님. 복구 도구로 되살릴 가능성 있음 | 실습용 계정 사용을 권장 |
| **AI 도구, 채팅, 이슈 트래커** | `mitmweb` 화면 캡처나 원본 파일을 붙여넣으면 외부로 전송됨 | 마스킹된 `auth.log`만 공유. 원본, 화면 캡처 공유 금지 |
| 화면 공유, 녹화 | mitmweb에는 원문이 보임 | 공유 중에는 mitmweb 탭을 닫기 |

## 7. 권장 사항

1. **실습용 계정을 쓰세요.** 진짜 계정이라면 끝난 뒤 비밀번호를 바꾸고 "모든 기기에서 로그아웃"을 하는 게 가장 확실합니다.
2. 끝나면 **반드시 `bash live-stop.sh`** 를 실행하세요. 다시 `live-a.sh`나 `live-b.sh`를 실행해도 시작할 때 이전 세션을 먼저 정리합니다.
3. Google 등 일부 서비스는 프록시나 원격 화면 환경을 "안전하지 않은 브라우저"로 보고 로그인을 막을 수 있습니다. 실패가 아니라 그 서비스의 보안 정책입니다.
4. 방문 기록까지 남기기 싫으면 종료 후 결과 폴더를 통째로 지우세요. 다음 `live-a.sh`/`live-b.sh` 실행 때도 해당 폴더는 새로 만들어집니다. `--keep-bodies`로 남긴 본문(`out/kept/`)도 함께 지우세요.
   ```bash
   bash live-stop.sh && rm -rf out/live-a out/live-b out/kept
   ```
5. `requests.log`, `auth.log`를 다른 사람이나 AI 도구에 보여 줄 때는 **방문 기록을 공유하는 것**이라고 생각하세요. 필요한 줄만 골라서 공유하는 게 좋습니다.

## 8. 검증 결과 (2026-12-03)

가짜 값(`FAKEPASS-1234`, `FAKESID-...`, `FAKETOKEN-...`, `FAKE-999` 등)으로 로그인 폼, JSON 로그인, Bearer 토큰, 쿼리 토큰, Set-Cookie를 보내 확인했습니다.

| 확인 | A | B |
|---|---|---|
| `requests.log`, `auth.log`에 원문 | 0건 | 0건 |
| `live-stop.sh` 전 원본(`objects/`)에 원문 | - | 있음 (예상대로) |
| `live-stop.sh` 후 `out/live-*` 전체에 원문 | 0건 | 0건 |
| 브라우저 프로필 볼륨 | 삭제됨 | 삭제됨 |

### 응답 본문 저장 옵션 검증 (2026-12-03, 가짜 값)

| 확인 | 결과 |
|---|---|
| 옵션 없이 `live-a.sh` | `bodies/`, `bodies-index.tsv` 생성 안 됨. 마스킹 로그 원문 0건 |
| `--save-bodies --save-domain=postman-echo.com --save-types=application/json` | postman-echo JSON 2개만 저장. example.com(다른 도메인), 302 HTML(다른 종류), 브라우저 시작 페이지는 제외 |
| `bodies-index.tsv`의 URL | `?access_token=***(9)`: 쿼리 원문 0건 |
| `bodies/` 원문 | 에코 응답 2개 파일에 가짜 비밀번호 있음 (예상대로, 그래서 기본 삭제) |
| 마스킹 로그(`requests.log`, `auth.log`) | 원문 0건 (옵션을 켜도 변화 없음) |
| `--save-domain`/`--save-types`만 쓰고 `--save-bodies` 없음 | 안내 출력, 본문 저장 안 함 |
| `--save-bodies`만 (도메인 미지정) | 광고, 추적 업체까지 저장된다는 경고 출력 |
| 기본 `live-stop.sh` | `bodies/`, `bodies-index.tsv` 삭제 |
| `live-stop.sh --keep-bodies` (A) | `out/kept/live-a-<시각>/`로 이동. 다음 세션 시작 후에도 유지 |
| `live-stop.sh --keep-objects` (B, `snap.sh` 없이) | 마지막 분석 후 `objects/` 86개가 `out/kept/live-b-<시각>/`로 이동. `capture.pcap`, `sslkeys.log` 삭제. 마스킹 로그 원문 0건 |
