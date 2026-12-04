# 사용 설명서

이 문서는 실습을 **실행하고 결과를 읽는 법**을 다룹니다.
원리는 [실습 A](lab-a-mitmproxy.md)와 [실습 B](lab-b-sslkeylog.md) 문서에, 요구사항과 설계는 [SPEC](SPEC.md)에 있습니다.

## 1. 준비

| 항목 | 요구 |
|---|---|
| Docker | Docker Desktop (Compose v2 포함). 실행 중이어야 함 |
| 셸 | Windows는 **Git Bash**. macOS/Linux는 기본 bash |
| 디스크 | 자동 실습 약 1.2GB. 대화형 모드를 쓰면 약 4.5GB 추가 (화면 있는 브라우저 이미지) |
| 네트워크 | 이미지 다운로드와 대상 사이트 접속용 인터넷 |

확인:
```bash
docker version
docker compose version
```

## 2. 실행

```bash
cd /c/tastks_ghwo6/packet

bash run-all.sh                         # 실습 A + B + 비교 리포트 (권장)
bash run-all.sh https://example.com     # 다른 사이트로

bash run-lab-a.sh [URL]                 # 실습 A만
bash run-lab-b.sh [URL]                 # 실습 B만
```

- 첫 실행은 이미지 빌드 때문에 몇 분 걸립니다. 이후에는 1~2분입니다.
- 실행할 때마다 `out/lab-a`, `out/lab-b`를 지우고 새로 만듭니다.
- 끝나면 컨테이너는 자동으로 내려갑니다.

## 3. 결과 읽기

### 3.1 콘솔 출력의 단계 번호

| 표시 | 누구 입장 | 볼 것 |
|---|---|---|
| `[A-1]` | 2번 | "인증서 오류로 로드 실패"면 정상 |
| `[A-2]` | 2번 | `lab-mitm-ca  C,,`가 나오면 CA 등록 성공 |
| `[A-3]` | 2번 | `INJECTED BY 1st CONTAINER`가 나오면 1번이 페이지를 고친 것 |
| `[A-5]` | 2번 | 발급자가 `mitmproxy`면 MITM 탐지 성공 |
| `[A-4]` | 1번 | 가로챈 요청 목록과 저장된 JS |
| `[B-1]` | 2번 | 세션 키 줄 수가 0보다 커야 함 |
| `[B-1b]` | 2번 | 발급자가 실제 CA (예: Let's Encrypt) |
| `[B-2]` | 1번 | 키 없이: 도메인만 보이고 요청 0건 |
| `[B-3]` | 1번 | 키 넣고: 요청 목록과 JS 파일 |
| `[A-6]`, `[B-4]` | 1번 | JS 포매팅. `실패 0`이면 정상. 파싱에 실패한 파일은 원본이 그대로 복사됨 |

### 3.2 비교 리포트 `out/report.md`
- **요약 표**: A와 B의 요청 수, JS 수, 수정 가능 여부, 인증서 발급자
- **JS 교차 검증**: 같은 JS의 SHA-256이 A와 B에서 일치하면 `O`. 두 방식 모두 원본을 얻었다는 증거입니다.

### 3.3 직접 열어볼 파일
| 파일 | 보는 법 |
|---|---|
| `out/lab-a/requests.log` | 텍스트 편집기 |
| `out/lab-a/js-pretty/`, `out/lab-b/js-pretty/` | **편집기. 읽을 때는 이쪽.** Prettier로 줄바꿈과 들여쓰기를 한 사본 |
| `out/lab-a/js/` | 1번이 가로챈 JS 원문 (압축된 그대로. 해시 비교용) |
| `out/lab-a/page-trusted.html` | 편집기에서 `mitm-injected` 검색 |
| `out/lab-b/capture.pcap` | Wireshark (아래 4.2) |

## 4. 응용

### 4.1 다른 사이트로 해보기
```bash
bash run-all.sh https://example.com
```
- 사이트에 따라 JS가 없거나 `</body>`가 없어서 A-3 주입이 안 될 수 있습니다. 실패가 아니라 조건 차이입니다.
- 로그인이 필요한 페이지는 headless 브라우저가 로그인하지 않으므로 로그인 화면만 받습니다.

### 4.2 Wireshark로 실습 B 보기
1. `out/lab-b/capture.pcap` 열기
2. 편집 → 설정 → Protocols → TLS → **(Pre)-Master-Secret log filename** = `out/lab-b/sslkeys.log`
3. 표시 필터 `http2` 입력 → 요청과 응답 확인
4. 파일 → 객체 내보내기 → HTTP → JS 등 저장

키를 지정하기 전과 후를 비교해 보세요. 지정 전에는 `http2` 필터 결과가 비어 있습니다.

### 4.3 tshark로 직접 질의
```bash
docker compose --profile b run --rm -T --entrypoint tshark keylog-analyze \
  -r /out/capture.pcap -o tls.keylog_file:/out/sslkeys.log -Y http2.headers -V
```

### 4.4 대화형 모드: 직접 서핑하면서 원하는 페이지에서 확인

> **로그인할 계획이면 먼저 [SENSITIVE-DATA.md](SENSITIVE-DATA.md)를 읽으세요.** 비밀번호와 쿠키가 어디에 남는지 정리돼 있습니다.

컨테이너 안에 화면이 있는 Chromium을 띄우고, 내 PC 브라우저 탭에서 그 화면을 조작합니다.
호스트 PC에는 CA를 설치하지 않습니다.

| 명령 | 하는 일 |
|---|---|
| `bash live-a.sh` | 대화형 A 시작. 화면 `127.0.0.1:3000`, mitmweb `127.0.0.1:8081` |
| `bash live-b.sh` | 대화형 B 시작. 화면 `127.0.0.1:3000`. 1번은 계속 캡처 |
| `bash snap.sh [도메인]` | 지금까지의 결과 정리. **A: 선택**(JS 포매팅만), **B: 필수**(복호화). 여러 번 실행 가능. 아래 "snap.sh와 도메인" 참고 |
| `bash live-stop.sh` | 종료. 컨테이너, 브라우저 프로필, 민감한 원본 자동 삭제 |
| `bash live-a.sh --save-bodies ...` | (선택) 응답 본문(HTML, 이미지, JSON, 문서)도 `out/live-a/bodies/`에 저장. 아래 4.5 |
| `bash live-stop.sh --keep-bodies` | (선택) 종료하면서 `bodies/`(A) 또는 `objects/`(B)를 `out/kept/`로 옮겨 남김. `--keep-objects`도 같은 뜻 |

- 첫 실행은 브라우저 이미지(약 4.4GB) 때문에 몇 분 걸립니다.
- A와 B는 같은 포트(3000)를 써서 동시에 켤 수 없습니다. 시작할 때 이전 세션을 자동으로 정리합니다.

**대화형 A 흐름**
1. `bash live-a.sh` → 브라우저에서 `http://127.0.0.1:3000`, `http://127.0.0.1:8081` 탭 열기
2. 3000 탭에서 원하는 페이지까지 이동
3. 8081(mitmweb) 탭에서 실시간 확인. 검색창에 `~d 도메인`으로 거르고, 요청을 누르면 헤더와 본문이 보임
   - `out/live-a/requests.log`, `auth.log`, `js/`는 **서핑하는 동안 자동으로 계속 기록**됩니다. 따로 할 일이 없습니다
4. (선택) 읽기 좋게 정리된 JS가 필요하면 `bash snap.sh` → `out/live-a/js-pretty/` 생성 + 최근 기록 요약 출력
   - 자동으로 갱신되지 않으므로, 이후 받은 JS까지 보려면 다시 실행
5. `bash live-stop.sh`

**대화형 B 흐름**
1. `bash live-b.sh` → `http://127.0.0.1:3000`에서 서핑. 이 동안 1번은 **캡처만** 하고, 결과 파일은 아직 없음
2. 원하는 페이지가 나오면 `bash snap.sh` (**필수**) → 그 시점까지 복호화해서 `requests.log`, `auth.log`, `js/`, `js-pretty/` 생성
3. 원문은 `out/live-b/capture.pcap` + `sslkeys.log`를 Wireshark로 (4.2와 같은 방법). `live-stop.sh` 때 삭제됩니다
4. `bash live-stop.sh`

**snap.sh와 도메인**

`bash snap.sh [도메인]`의 도메인은 **터미널에 보여 줄 것만 거르는 용도**입니다. 넣지 않아도 됩니다.

| | 파일 (`requests.log`, `auth.log`, `js/`, `js-pretty/`) | 터미널 출력 |
|---|---|---|
| `bash snap.sh` | 전부 | 모든 사이트 중 최근 요청 15개, 인증 항목 5건 |
| `bash snap.sh example.com` | 전부 (똑같음) | `example.com`이 들어간 것만 15개, 5건 |

광고, 추적 도메인 요청이 많아 보려는 사이트가 최근 목록에 안 보일 때 도메인을 넣으세요.

> 헷갈리기 쉬운 것: `live-a.sh --save-domain=`의 도메인은 다릅니다. 이쪽은 **응답 본문을 실제로 저장할 범위**를 정합니다 (4.5). `--save-bodies`를 쓰지 않으면(기본) 필요 없습니다.

**snap.sh 출력 예 (가짜 값으로 테스트)**
```
=== 인증 관련 (쿠키, 토큰, 로그인 폼 / 값은 가림) ===
  16:22:27 POST 200 https://postman-echo.com/post
    요청 Cookie: SID=***(14); theme=***(4)
    요청 본문: username=(4자), password=***(13), remember=(1자)
    응답 Set-Cookie: sails.sid=***(88); Path=/; HttpOnly
```

**화면 사용 팁**
- 한글 입력이 잘 안 되면, 화면 왼쪽 사이드바의 클립보드에 붙여넣은 뒤 브라우저에서 `Ctrl+V`
- 화면이 검게 나오면 새로고침. 그래도 안 되면 `bash live-stop.sh` 후 다시 시작

### 4.5 응답 본문(HTML, 이미지, JSON, 문서)도 파일로 남기기 (선택)

> 응답 본문은 **원문**입니다 (로그인 후 페이지, 토큰이 든 JSON 등). 그래서 기본은 꺼져 있습니다. 먼저 [SENSITIVE-DATA.md 2-1장](SENSITIVE-DATA.md)을 읽으세요.

**대화형 A: 서핑하는 동안 저장**
```bash
bash live-a.sh --save-bodies --save-domain=example.com --save-types=text/html,application/json,image/
```
| 옵션 | 환경변수 | 기본 | 뜻 |
|---|---|---|---|
| `--save-bodies` | `SAVE_BODIES=1` | 꺼짐 | 켜기. 이게 없으면 아래 옵션은 무시됨 (안내가 나옴) |
| `--save-domain=a.com,b.com` | `SAVE_DOMAIN` | 전체 | 이 도메인과 하위 도메인(`www.a.com`, `cdn.a.com`)만. **지정 권장** |
| `--save-types=text/html,image/` | `SAVE_TYPES` | 전체 | Content-Type 앞부분 일치. `image/`는 모든 이미지 |
| `--save-max-mb=20` | `SAVE_MAX_MB` | 20 | 이보다 큰 본문은 저장하지 않고 색인에 `(건너뜀: ...)`으로만 기록 |

결과
- `out/live-a/bodies/00001_도메인_경로.확장자`: 순번, 도메인, 경로, Content-Type에 맞는 확장자
- `out/live-a/bodies-index.tsv`: `파일명 <TAB> Content-Type <TAB> 크기(바이트) <TAB> URL`. URL 쿼리의 민감한 값은 가림
- 기존 `js/`, `requests.log`, `auth.log`는 옵션과 상관없이 그대로 (JS는 `js/`와 `bodies/` 양쪽에 저장될 수 있음)
- `snap.sh`가 저장된 본문 개수를 함께 보여 줌

**대화형 B: 이미 `objects/`로 복원됨**
대화형 B는 `snap.sh`가 응답 본문을 `out/live-b/objects/`에 복원합니다. 별도 시작 옵션은 없고, 종료할 때 남길지만 정합니다.

**종료할 때 남기기**
```bash
bash live-stop.sh                 # 기본: bodies/, objects/ 삭제
bash live-stop.sh --keep-bodies   # out/kept/<모드>-<시각>/ 로 옮겨 남김 (--keep-objects도 같음)
```
- `out/live-a`, `out/live-b`는 다음 세션을 시작할 때 통째로 지워지므로, 남기는 본문은 그 밖의 `out/kept/`로 옮깁니다.
- 대화형 B는 종료 직전에 캡처를 한 번 더 분석합니다. `snap.sh`를 안 했어도 마지막까지의 본문이 남습니다.
- `capture.pcap`, `sslkeys.log`는 이 옵션을 써도 **항상 삭제**됩니다.
- 다 봤으면 `rm -rf out/kept`

## 5. 문제 해결

| 증상 | 원인 | 해결 |
|---|---|---|
| `Cannot connect to the Docker daemon` | Docker Desktop이 꺼져 있음 | Docker Desktop 실행 |
| `실행 환경 문제: WSL(Linux) bash에서 실행됐습니다` (구버전: `docker could not be found in this WSL 2 distro`, live 스크립트의 "응답 없음", `rm: Permission denied`) | PowerShell에서 `bash`를 치면 Git Bash가 아니라 **WSL(Ubuntu)의 bash**가 실행됨. 모든 스크립트가 시작할 때 `env-check.sh`로 이를 감지해 멈춤 | Git Bash 창에서 실행하거나, PowerShell에서 `& "C:\Program Files\Git\bin\bash.exe" live-a.sh` |
| `tee: out/lab-a.log: No such file or directory` | 새로 clone해서 `out/`이 없음 (구버전 run-all.sh) | 최신 run-all.sh는 `out/`을 먼저 만듦 |
| 첫 실행이 매우 오래 걸림 | 이미지 다운로드와 빌드 | 정상. 두 번째부터 빠름 |
| A-2에서 멈춤 | `certutil`이 비밀번호 입력 대기 | 최신 `client/run-mitm.sh`인지 확인 (DB가 있으면 `-N` 생략). 멈춘 컨테이너는 `docker compose --profile a down` |
| `mitm CA 인증서가 안 보임` | mitm-gw가 30초 안에 CA를 못 만듦 | `docker compose --profile a logs mitm-gw` 확인 |
| `$'\r': command not found` | 스크립트가 CRLF로 저장됨 | 이미지 안 스크립트는 빌드 시 자동 변환. 호스트 스크립트는 `sed -i 's/\r$//' *.sh` |
| B-3 요청 0건 | 키 파일이 비었거나 캡처가 늦게 시작 | `out/lab-b/sslkeys.log` 줄 수 확인 후 재실행 |
| 리포트 JS 일치가 `X` | 사이트가 요청마다 다른 JS를 줌 (예: 매번 바뀌는 토큰, 광고 스크립트). 매칭은 내용 해시 기준 | `out/lab-a/js`와 `out/lab-b/objects`를 직접 비교 |
| `포매팅: C:/Program Files/Git/out/... 없음` | Git Bash가 `/out/...` 인자를 Windows 경로로 바꿈 | 최신 run-lab 스크립트는 `MSYS_NO_PATHCONV=1`로 막음 |
| `127.0.0.1:3000`이 안 열림 | 브라우저 컨테이너가 아직 시작 중 | 1~2분 기다린 뒤 새로고침. `docker compose --profile live-a logs live-browser-a` |
| 대화형 A에서 "연결이 비공개로 설정되어 있지 않습니다" | CA 등록 전에 브라우저가 시작됨 | `docker logs packet-live-browser-a-1 \| grep lab`에서 `CA 등록 완료` 확인. 없으면 재시작 |
| 대화형 B의 `snap.sh`에서 "세션 키 파일이 비어 있음" | 아직 HTTPS 접속이 없음 | 아무 HTTPS 페이지를 연 뒤 다시 실행 |
| Google 로그인 거부 ("안전하지 않은 브라우저") | 서비스 측 정책 | 다른 사이트나 실습용 사이트로 |
| 종료 후 곧바로 다시 시작했더니 `mitmweb ... 응답 없음` | 드물게 재현됨 (2026-12-03 테스트 중 2회, 이후 연속 재시작 4회는 정상). 직전 세션 정리와 겹친 것으로 추정 | `bash live-stop.sh` 후 몇 초 기다렸다가 다시 시작. 프록시 기능은 이 상태에서도 동작함 |
| `--save-domain`을 줬는데 본문이 안 쌓임 | `--save-bodies`를 빠뜨림 | 시작할 때 `참고: ... 함께 써야 적용됩니다` 안내가 나옴. `--save-bodies` 추가 |
| `--keep-bodies`로 종료했는데 "남길 응답 본문이 없었음" | A를 `--save-bodies` 없이 시작했거나, B에서 HTTPS 요청이 없었음 | 다음 세션에서 옵션을 켜고 시작 |
| 대화형 시작 시 `port is already allocated` (3000, 8081) | 다른 프로그램이 포트 사용 중 | 해당 프로그램 종료, 또는 compose의 왼쪽 포트 번호 변경 |
| 컨테이너가 남아 있음 | 중간에 강제 종료 | `docker compose --profile a --profile b down` |

## 6. 정리 (삭제)

```bash
bash live-stop.sh                                         # 대화형 모드 정리 (프로필, 민감한 원본)
docker compose --profile a --profile b --profile live-a --profile live-b down -v --rmi local   # 컨테이너와 빌드한 이미지 삭제
docker rmi linuxserver/chromium:b8f70cfa-ls65 alpine/socat:1.8.1.1                         # 대화형용 이미지 삭제
docker rmi mitmproxy/mitmproxy:11.0.2                      # 받은 이미지 삭제
rm -rf out/                                                # 결과물 (CA 개인키, 세션 키 포함) 삭제
```

## 7. 주의

- 자기 컨테이너의 트래픽에만 사용하세요. 다른 사람의 통신에 쓰면 불법입니다.
- `out/certs/`와 `out/lab-b/sslkeys.log`는 비밀 정보입니다. 공유하지 마세요.
