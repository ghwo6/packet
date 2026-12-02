# 사용 설명서

이 문서는 실습을 **실행하고 결과를 읽는 법**을 다룹니다.
원리는 [실습 A](lab-a-mitmproxy.md)와 [실습 B](lab-b-sslkeylog.md) 문서에, 요구사항과 설계는 [SPEC](SPEC.md)에 있습니다.

## 1. 준비

| 항목 | 요구 |
|---|---|
| Docker | Docker Desktop (Compose v2 포함). 실행 중이어야 함 |
| 셸 | Windows는 **Git Bash**. macOS/Linux는 기본 bash |
| 디스크 | 약 1.2GB (브라우저 이미지 약 900MB + mitmproxy + 분석 이미지) |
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

### 4.4 mitmproxy 웹 UI로 보기 (수동 설정)
`docker-compose.yml`의 `mitm-gw`를 아래처럼 바꾸면 `http://127.0.0.1:8081`에서 흐름을 볼 수 있습니다.
```yaml
    command: >
      mitmweb --web-host 0.0.0.0 --listen-port 8080 --set confdir=/certs
      -s /addon/capture.py
    ports: ["127.0.0.1:8081:8081"]
```
`ports`가 있으면 외부 네트워크 쪽으로 포트가 열리므로 반드시 `127.0.0.1`에만 묶으세요.

## 5. 문제 해결

| 증상 | 원인 | 해결 |
|---|---|---|
| `Cannot connect to the Docker daemon` | Docker Desktop이 꺼져 있음 | Docker Desktop 실행 |
| `The command 'docker' could not be found in this WSL 2 distro` | PowerShell에서 `bash`를 치면 Git Bash가 아니라 **WSL(Ubuntu)의 bash**가 실행됨 | Git Bash 창에서 실행하거나, PowerShell에서 `& "C:\Program Files\Git\bin\bash.exe" run-all.sh` |
| `tee: out/lab-a.log: No such file or directory` | 새로 clone해서 `out/`이 없음 (구버전 run-all.sh) | 최신 run-all.sh는 `out/`을 먼저 만듦 |
| 첫 실행이 매우 오래 걸림 | 이미지 다운로드와 빌드 | 정상. 두 번째부터 빠름 |
| A-2에서 멈춤 | `certutil`이 비밀번호 입력 대기 | 최신 `client/run-mitm.sh`인지 확인 (DB가 있으면 `-N` 생략). 멈춘 컨테이너는 `docker compose --profile a down` |
| `mitm CA 인증서가 안 보임` | mitm-gw가 30초 안에 CA를 못 만듦 | `docker compose --profile a logs mitm-gw` 확인 |
| `$'\r': command not found` | 스크립트가 CRLF로 저장됨 | 이미지 안 스크립트는 빌드 시 자동 변환. 호스트 스크립트는 `sed -i 's/\r$//' *.sh` |
| B-3 요청 0건 | 키 파일이 비었거나 캡처가 늦게 시작 | `out/lab-b/sslkeys.log` 줄 수 확인 후 재실행 |
| 리포트 JS 일치가 `X` | 사이트가 요청마다 다른 JS를 줌 (예: 매번 바뀌는 토큰, 광고 스크립트). 매칭은 내용 해시 기준 | `out/lab-a/js`와 `out/lab-b/objects`를 직접 비교 |
| `포매팅: C:/Program Files/Git/out/... 없음` | Git Bash가 `/out/...` 인자를 Windows 경로로 바꿈 | 최신 run-lab 스크립트는 `MSYS_NO_PATHCONV=1`로 막음 |
| 컨테이너가 남아 있음 | 중간에 강제 종료 | `docker compose --profile a --profile b down` |

## 6. 정리 (삭제)

```bash
docker compose --profile a --profile b down --rmi local   # 컨테이너와 빌드한 이미지 삭제
docker rmi mitmproxy/mitmproxy:11.0.2                      # 받은 이미지 삭제
rm -rf out/                                                # 결과물 (CA 개인키, 세션 키 포함) 삭제
```

## 7. 주의

- 자기 컨테이너의 트래픽에만 사용하세요. 다른 사람의 통신에 쓰면 불법입니다.
- `out/certs/`와 `out/lab-b/sslkeys.log`는 비밀 정보입니다. 공유하지 마세요.
