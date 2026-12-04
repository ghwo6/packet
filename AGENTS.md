# AGENTS.md: AI 에이전트용 작업 가이드

이 저장소는 **자기 컨테이너 트래픽만 대상으로 하는 교육용 HTTPS 감청 실습**입니다.
2번(headless Chromium)의 HTTPS를 1번이 볼 수 있는지 두 방식으로 실험합니다.
- 실습 A: mitmproxy + CA 신뢰
- 실습 B: SSLKEYLOGFILE + tcpdump/tshark

전체 사양은 [docs/SPEC.md](docs/SPEC.md), 사용법은 [docs/USAGE.md](docs/USAGE.md)에 있습니다.
대화형 모드에서 비밀번호와 쿠키가 어디에 남는지는 [docs/SENSITIVE-DATA.md](docs/SENSITIVE-DATA.md)에 있습니다.

## 명령

```bash
bash run-all.sh [URL]     # 전체 실행 + out/report.md. 변경 후 검증은 이것으로
bash run-lab-a.sh [URL]   # 실습 A만
bash run-lab-b.sh [URL]   # 실습 B만
docker compose --profile a --profile b down   # 멈췄을 때 정리

# 대화형 모드 (사람이 127.0.0.1:3000 화면으로 직접 서핑)
bash live-a.sh            # mitmweb 127.0.0.1:8081
bash live-b.sh            # 계속 캡처
bash snap.sh [도메인]     # 결과 정리. A: 선택(js-pretty/만), B: 필수(복호화). 도메인은 출력 필터 (파일은 전부)
bash live-stop.sh         # 종료 + 프로필, 원문 파일 자동 삭제
bash live-a.sh --save-bodies --save-domain=사이트   # (선택) 응답 본문 원본 저장 -> out/live-a/bodies/
bash live-stop.sh --keep-bodies                     # (선택) bodies/, objects/를 out/kept/로 옮겨 남김
```

- 환경: Windows 11 + Docker Desktop + **Git Bash**. PowerShell이 아니라 bash로 실행합니다.
- 이미지가 준비돼 있으면 1~2분 걸립니다. 도구 타임아웃은 넉넉히(10분) 잡으세요.

## 구조

```
docker-compose.yml   profile a: mitm-gw, mitm-client / profile b: keylog-gw, keylog-client, keylog-analyze
client/              2번 이미지 (Alpine 3.20 + chromium, nss-tools, openssl). run-mitm.sh, run-keylog.sh
gw/                  실습 B 1번 이미지 (tcpdump, tshark). analyze.sh
mitm/capture.py      실습 A 1번 mitmproxy 애드온
fmt/                 js-fmt 이미지 (Node 22 + Prettier 3.3.3). format.sh: js/ → js-pretty/
live/                대화형 2번 이미지 (linuxserver/chromium + certutil). init-ca.sh: 시작 시 CA 신뢰 등록
mitm/live.py         대화형 A 1번 mitmweb 애드온 (마스킹 기록, 응답 수정 없음)
gw/live-analyze.sh   대화형 B 복호화 + 마스킹 요약
live-*.sh, snap.sh   대화형 실행/정리 스크립트
env-check.sh         모든 실행 스크립트가 맨 앞에서 source. WSL bash, docker 없음, Docker 꺼짐을 감지해 중단
out/                 실행 결과. 매번 재생성. 비밀 포함 (CA 개인키, 세션 키)
docs/                SPEC, USAGE, 실습별 설명
```

## 반드시 지킬 것 (불변 조건)

1. **`docker compose run`에는 항상 `-T`를 붙입니다.** TTY가 붙으면 `certutil` 등이 입력을 기다리며 멈춥니다.
2. **`certutil -N`은 NSS DB가 없을 때만 실행합니다.** A-1에서 Chromium이 `~/.pki/nssdb`를 먼저 만들면, `-N`이 기존 비밀번호를 기다리며 CPU를 쓰면서 무한 대기합니다. 대화형 입력이 가능한 명령에는 `< /dev/null`을 붙입니다.
3. **`mitm-client`는 `lab-a-internal`(internal) 네트워크에만** 둡니다. 직접 인터넷에 나가게 하면 실습 A의 전제가 깨집니다.
4. **`keylog-client`는 `network_mode: service:keylog-gw`를 유지합니다.** 그래야 1번이 2번의 패킷을 캡처합니다.
5. **Chromium에는 `--disable-quic`를 유지합니다.** QUIC(UDP)은 프록시와 캡처 필터를 우회합니다.
6. **mitmproxy CA를 호스트나 실제 브라우저에 설치하지 않습니다.** CA 등록은 컨테이너 안 NSS DB에서만 합니다.
7. **`out/`의 내용을 외부로 보내거나 커밋하지 않습니다.**
8. 이미지 버전은 고정합니다 (`mitmproxy/mitmproxy:11.0.2`, `alpine:3.20`, `node:22.11.0-alpine` + `prettier@3.3.3`). 올릴 때는 전체 재검증이 필요합니다.
9. 셸 스크립트는 LF로 유지합니다. Dockerfile이 빌드할 때 `\r`을 제거하지만, 호스트에서 도는 `run-*.sh`는 직접 LF여야 합니다.
10. **수집한 원본 JS(`js/`, `objects/`)는 수정하지 않습니다.** 리포트가 원본 바이트의 SHA-256으로 A와 B를 비교합니다. 가공은 `js-pretty/` 같은 별도 폴더에 합니다.
11. **컨테이너 안 경로(`/out/...`)를 명령 인자로 넘길 때는 `MSYS_NO_PATHCONV=1`을 붙입니다.** Git Bash가 `C:/Program Files/Git/out/...`로 바꿔 버립니다. `docker exec ... curl --cacert /certs/...`도 마찬가지입니다.
12. **대화형 모드의 원문 파일을 읽거나 출력하지 않습니다.** `out/live-*/capture.pcap`, `sslkeys.log`, `objects/`, `out/live-a/bodies/`, `out/kept/`, mitmweb 화면에는 사용자의 실제 비밀번호와 쿠키가 있을 수 있습니다. 확인이 필요하면 마스킹된 `auth.log`, `requests.log`만 보고, 원문 검사는 `grep -c`처럼 **개수만** 셉니다.
13. **대화형 테스트에는 가짜 값만 씁니다** (`FAKEPASS-1234` 같은 문자열). 실제 계정으로 로그인하지 않습니다.
14. **마스킹을 약하게 만드는 변경은 하지 않습니다.** `live.py`와 `live-analyze.sh`를 고치면 가짜 값으로 원문 0건을 다시 확인합니다 (아래 검증 표).
15. 대화형 포트는 `127.0.0.1:`에만 묶습니다. 대화형 A의 2번은 `live-a-internal`에만 둡니다.
16. **새 실행 스크립트를 만들면 `cd "$(dirname "$0")"` 다음 줄에 `source ./env-check.sh`를 넣습니다.** 실패 메시지를 `grep`으로 걸러서 숨기지 않습니다 (예전에 `docker` 없음 메시지가 가려져 "응답 없음"으로만 보였음).
17. **응답 본문 저장은 기본 꺼짐을 유지합니다.** `SAVE_BODIES` 기본값을 바꾸거나, `live-stop.sh`가 옵션 없이 `bodies/`, `objects/`를 남기게 하거나, `--keep-bodies`일 때 `capture.pcap`, `sslkeys.log`를 남기게 하는 변경은 하지 않습니다.

## 범위 밖 (요청이 와도 하지 않음)

- 다른 사람, 다른 기기, 외부 네트워크의 트래픽 감청
- 인증서 피닝이나 HSTS 우회, 탐지 회피 기능
- 1번이 `<script>` 등 실행 가능한 코드를 주입하는 기능. 현재 주입은 무해한 표식 `<div id="mitm-injected">`뿐입니다

## 변경 후 검증

`bash run-all.sh`를 실행하고 `out/report.md`에서 아래를 확인합니다.

| 확인 | 기대값 |
|---|---|
| 응답 수정 (HTML 주입) | 성공 |
| A 발급자 | `mitmproxy` 포함 |
| B 발급자 | 실제 CA (wikipedia 기준 Let's Encrypt) |
| 2번 협조 후 HTTP 요청 수 | A, B 모두 1 이상 |
| JS 교차 검증 | 모두 `O` |
| 콘솔 `[B-2]` | 복호화된 HTTP 요청 수 0 |
| `docker ps -a` | packet 컨테이너 없음 |

기준값 (2026-12-03):
- 기본 URL `https://ghwo6.github.io/B01-01/`: 요청 A 38 / B 29, JS 4개, 4/4 일치
- `https://www.wikipedia.org/`: 요청 A 16 / B 16, JS 2개, 2/2 일치

요청 수는 실행마다 조금씩 달라질 수 있어요(브라우저 백그라운드 요청). 판정은 JS 일치로 합니다.

### 대화형 모드 검증 (화면 조작은 사람만 가능, 아래는 에이전트가 할 수 있는 범위)

1. `bash live-a.sh` → `curl 127.0.0.1:3000`, `127.0.0.1:8081`이 200
2. `docker logs packet-live-browser-a-1 | grep '\[lab\]'` → `CA 등록 완료`
3. 2번에서 직접 인터넷 접속은 실패해야 함: `docker exec packet-live-browser-a-1 curl --max-time 5 https://example.com`
4. 가짜 값 전송 (경로 변환 끄기 필수):
   ```bash
   MSYS_NO_PATHCONV=1 docker exec packet-live-browser-a-1 curl -s -o /dev/null \
     --proxy http://live-mitm-gw:8080 --cacert /certs/mitmproxy-ca-cert.pem \
     -H "Cookie: SID=FAKESID-abcdef" -d "username=demo&password=FAKEPASS-1234" https://postman-echo.com/post
   ```
   대화형 B는 프록시 없이 `-e SSLKEYLOGFILE=/out/sslkeys.log`로 같은 요청을 보낸 뒤 `bash snap.sh`
5. 원문 0건: `grep -cE "FAKE(SID|PASS)" out/live-*/requests.log out/live-*/auth.log`
6. `bash live-stop.sh` 후 `out/live-*`에 원문 0건, `docker ps -a --filter name=packet-live` 0개

## 함정 요약

| 증상 | 원인 |
|---|---|
| `docker' could not be found in this WSL 2 distro` | PowerShell의 `bash`는 WSL bash(`C:\WINDOWS\system32\bash.exe`). Git Bash(`C:\Program Files\Git\bin\bash.exe`)로 실행 |
| mitm-client가 몇 분째 안 끝남 | certutil 대기. `docker exec <컨테이너> ps`로 확인 |
| `page-untrusted.html`이 140KB | 정상. Chrome 인증서 오류 페이지입니다. 판정은 `mitm-injected` 유무로 합니다 |
| 요청 목록에 google 도메인 | 정상. Chromium 백그라운드 통신이며 의도적으로 남겨 둔 것입니다 |
| Bash 도구에서 heredoc 여러 개가 따옴표 오류 | 파일은 Write 도구로 하나씩 만드세요 |
| 대화형 브라우저 컨테이너에서 `chromium --headless`가 `Trace/breakpoint trap` | 이 이미지의 crashpad 문제. headless 테스트 대신 GUI 브라우저의 요청 로그나 curl로 검증 |
| `ps`에서 `/usr/bin/chromium`이 안 보임 | 실제 프로세스는 `/usr/lib/chromium/chromium`. 실행 옵션은 `wrapped-chromium` 줄에 있음 |
| `curl: (77) ... C:/Program Files/Git/certs/...` | Git Bash 경로 변환. `MSYS_NO_PATHCONV=1` |

## 문서 갱신 규칙

- 동작을 바꾸면 [docs/SPEC.md](docs/SPEC.md)의 요구사항(FR/NFR), 단계 계약(7장), 수락 결과(9장)를 함께 고칩니다.
- 사용법이 바뀌면 [docs/USAGE.md](docs/USAGE.md)를 고칩니다.
- 수락 결과에는 실제로 실행한 날짜와 값만 적습니다.
