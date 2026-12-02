# 제품 요구사항 및 소프트웨어 사양서 (PRD / SPEC)

| 항목 | 내용 |
|---|---|
| 프로젝트 | HTTPS 감청 실습 랩 (packet) |
| 문서 버전 | 1.0 |
| 상태 | 구현 완료, 수락 테스트 통과 (2026-12-01) |
| 관련 문서 | [README](../README.md) · [사용 설명서](USAGE.md) · [실습 A](lab-a-mitmproxy.md) · [실습 B](lab-b-sslkeylog.md) · [에이전트 가이드](../AGENTS.md) |

---

## 1. 배경과 목적

### 1.1 배경
보안 학습 중 "브라우저 컨테이너의 트래픽을 다른 컨테이너가 받으면 그 안의 JS까지 볼 수 있다"는 주장을 들었다.
이 주장은 **조건부로만 참**이다. 요즘 웹은 HTTPS이고, TLS는 경로상의 관찰자로부터 내용을 숨기기 때문이다.

### 1.2 목적
컨테이너 2개로 다음 질문에 **재현 가능한 실험**으로 답한다.

1. 통신 담당 컨테이너(1번)는 **혼자서** 브라우저 컨테이너(2번)의 HTTPS 내용을 볼 수 있는가? → **아니다**
2. 2번이 1번에게 **무엇을 제공하면** 볼 수 있는가? → **CA 신뢰** 또는 **세션 키**
3. 두 방식은 무엇이 다르고, 2번은 감청을 **탐지**할 수 있는가?

### 1.3 비목표 (Non-goals)
- 다른 사람이나 외부 기기의 트래픽 감청 (범위 밖이며 불법)
- 인증서 피닝 우회, HSTS 우회, TLS 취약점 공격
- 상시 운영하는 프록시나 모니터링 도구
- GUI 브라우저 화면 제공 (headless 브라우저만 사용)

---

## 2. 대상 사용자

| 사용자 | 필요 |
|---|---|
| 보안 학습자 (주 사용자) | 명령 한 줄로 실험을 돌리고, 결과를 표로 비교하고, 원리를 문서로 이해 |
| AI 코딩 에이전트 | 구조, 명령, 불변 조건을 빠르게 파악해서 안전하게 수정하고 검증 ([AGENTS.md](../AGENTS.md)) |

---

## 3. 용어

| 용어 | 뜻 |
|---|---|
| 1번 / gw | 통신 담당 컨테이너. 트래픽을 중계하거나 캡처함 |
| 2번 / client | headless Chromium이 도는 브라우저 컨테이너 |
| MITM | 중간자. 양쪽과 각각 TLS를 맺고 평문을 중계 |
| CA | 인증서 발급 기관. 브라우저는 신뢰 목록에 있는 CA가 서명한 인증서만 받아들임 |
| NSS DB | Linux Chromium이 쓰는 인증서 저장소 (`~/.pki/nssdb`) |
| SSLKEYLOGFILE | TLS 세션 키를 파일로 기록하게 하는 환경변수 (NSS Key Log 형식) |
| SNI | TLS ClientHello에 평문으로 실리는 접속 도메인 이름 |
| Forward Secrecy | 연결마다 임시 키를 써서, 서버 개인키가 유출돼도 과거 트래픽은 안전한 성질 |

---

## 4. 기능 요구사항

ID는 수락 기준(9장)과 연결된다.

### 실습 A: mitmproxy
| ID | 요구사항 |
|---|---|
| FR-A1 | 2번은 인터넷에 직접 접근할 수 없고, 1번 프록시를 통해서만 통신해야 한다 |
| FR-A2 | 2번이 1번의 CA를 신뢰하지 않으면 HTTPS 접속이 실패하고, 1번 로그에 그 사실이 남아야 한다 |
| FR-A3 | 2번이 CA를 NSS DB에 신뢰로 등록하면 HTTPS 접속이 성공해야 한다 |
| FR-A4 | 1번은 모든 응답을 기록하고(`requests.log`), JS 응답 본문을 파일로 저장해야 한다 |
| FR-A5 | 1번은 HTML 응답을 수정할 수 있어야 하며, 수정 결과가 2번의 DOM에 나타나야 한다 |
| FR-A6 | 2번은 받은 인증서의 발급자를 확인해서 MITM을 탐지할 수 있어야 한다 |

### 실습 B: SSLKEYLOGFILE
| ID | 요구사항 |
|---|---|
| FR-B1 | 1번은 2번의 트래픽을 pcap으로 캡처해야 한다 (네트워크 스택 공유) |
| FR-B2 | 2번은 세션 키를 공유 볼륨의 파일로 기록해야 한다 |
| FR-B3 | 키 없이 분석하면 SNI 같은 메타데이터만 보이고 HTTP 요청은 0건이어야 한다 |
| FR-B4 | 키를 넣고 분석하면 HTTP/2 요청을 복원하고 JS 파일을 추출해야 한다 |
| FR-B5 | 분석은 네트워크가 없는 컨테이너에서 오프라인으로 수행해야 한다 |
| FR-B6 | 2번이 받은 인증서는 실제 CA 발급이어야 한다 (감청을 탐지할 수 없음을 보임) |

### 공통
| ID | 요구사항 |
|---|---|
| FR-C1 | 대상 URL을 실행 인자로 바꿀 수 있어야 한다 (기본 `https://www.wikipedia.org/`) |
| FR-C2 | `run-all.sh`는 A와 B를 연속 실행하고 `out/report.md` 비교 리포트를 만들어야 한다 |
| FR-C3 | 리포트는 A가 저장한 JS마다 B의 복원 파일 중 SHA-256이 같은 파일을 찾아 일치 여부를 보여야 한다 (파일명이 아니라 내용 기준) |
| FR-C4 | 각 실행은 이전 결과를 지우고 새로 만들어야 한다 (재현성) |
| FR-C5 | 실행이 끝나면 실습 컨테이너가 남지 않아야 한다 |
| FR-C6 | 수집한 JS를 사람이 읽기 좋게 포매팅한 사본을 `js-pretty/`에 만들어야 한다. 원본은 바꾸지 않는다 (FR-C3이 원본 바이트를 비교하므로) |

---

## 5. 비기능 요구사항

| ID | 요구사항 | 현재 상태 |
|---|---|---|
| NFR-1 | Windows (Docker Desktop + Git Bash)에서 동작 | 확인됨. CRLF는 이미지 빌드 시 제거 |
| NFR-2 | 전체 실행 시간: 이미지가 준비된 상태에서 3분 이내 | 약 1~2분 |
| NFR-3 | 상호작용 없이 끝까지 실행 (프롬프트 대기 금지) | `-T`, `< /dev/null`, NSS DB 처리로 보장 |
| NFR-4 | 실습 트래픽은 호스트 PC의 신뢰 저장소나 브라우저에 영향이 없어야 함 | CA는 컨테이너 안 NSS DB에만 등록 |
| NFR-5 | 외부 이미지 버전 고정 | `mitmproxy/mitmproxy:11.0.2`, `alpine:3.20`, `node:22.11.0-alpine` + `prettier@3.3.3` |
| NFR-6 | 디스크: 브라우저 이미지 약 900MB | 측정값 924MB |

---

## 6. 아키텍처

### 6.1 실습 A
```
 lab-a-internal (internal: true)          lab-a-external
┌────────────────────┐                 ┌──────────────────────────┐
│ mitm-client (2번)   │  HTTP 프록시     │ mitm-gw (1번)             │
│ Chromium headless  │ ──────────────> │ mitmdump :8080           │ ──TLS──> 인터넷
│ NSS DB             │ <── TLS(가짜) ── │ capture.py 애드온          │
└────────────────────┘                 └──────────────────────────┘
          ▲  /certs (읽기 전용)                    │ /certs (CA 생성)
          └──────────── out/certs ◄───────────────┘
```

### 6.2 실습 B
```
┌───────────────────── keylog-gw 네트워크 네임스페이스 ─────────────────────┐
│  keylog-gw (1번): tcpdump -i any -w capture.pcap 'port 443 or port 53'    │
│  keylog-client (2번): network_mode: service:keylog-gw, SSLKEYLOGFILE 설정  │ ──TLS──> 인터넷
└──────────────────────────────────────────────────────────────────────────┘
        │ capture.pcap, sslkeys.log (out/lab-b)
        ▼
  keylog-analyze (network_mode: none): tshark로 키 없이 / 키 넣고 분석
```

### 6.3 기술 선택과 이유
| 결정 | 이유 |
|---|---|
| Docker-in-Docker 대신 compose 서비스 2개 | 같은 목적을 더 단순하게 달성. 특권 모드가 필요 없음 |
| A는 internal 네트워크 | "1번만 통신 담당"을 설정이 아니라 구조로 강제 |
| B는 `network_mode: service:` | 2번의 패킷이 반드시 1번의 인터페이스를 지나게 함 |
| headless Chromium (`--dump-dom`) | 실제 브라우저처럼 JS를 실행하면서 결과를 파일로 남김 |
| `--disable-quic` | HTTP/3(UDP)는 프록시와 tcpdump 필터를 우회하므로 끔 |
| Compose profile `a` / `b` | 실습을 서로 독립적으로 실행 |

---

## 7. 컴포넌트 사양

| 파일 | 역할 | 입력 | 출력 |
|---|---|---|---|
| `docker-compose.yml` | 서비스 6개와 네트워크 정의 | 환경변수 `TARGET_URL` | - |
| `run-lab-a.sh [URL]` | A 실행: gw 기동 → client 실행 → 1번 관점 요약 → 정리 | URL (선택) | `out/lab-a/*`, 콘솔 |
| `run-lab-b.sh [URL]` | B 실행: gw 캡처 → client 접속 → gw 정지 → 분석 → 정리 | URL (선택) | `out/lab-b/*`, 콘솔 |
| `run-all.sh [URL]` | A, B 실행 후 리포트 생성 | URL (선택) | `out/report.md`, `out/lab-*.log` |
| `client/Dockerfile` | Alpine 3.20 + chromium, nss-tools, openssl, bash | - | 이미지 `packet-mitm-client` 등 |
| `client/run-mitm.sh` | 2번의 A 시나리오 (A-1 → A-2 → A-3 → A-5) | `/certs/mitmproxy-ca-cert.pem` | `page-*.html`, `issuer.txt` |
| `client/run-keylog.sh` | 2번의 B 시나리오 (B-1, B-1b) | `SSLKEYLOGFILE` | `page.html`, `sslkeys.log`, `issuer.txt` |
| `gw/Dockerfile` | Alpine 3.20 + tcpdump, tshark, file | - | - |
| `gw/analyze.sh` | 1번의 B 분석 (B-2 → B-3) | `capture.pcap`, `sslkeys.log` | 콘솔, `objects/` |
| `mitm/capture.py` | mitmproxy 애드온: 기록, JS 저장, HTML에 표식 주입 | HTTP 흐름 | `requests.log`, `js/`, `js-index.tsv` |
| `fmt/Dockerfile` | Node 22 + Prettier 3.3.3. 서비스 `js-fmt` (profile a, b 공통, `network_mode: none`) | - | - |
| `fmt/format.sh <원본> <출력>` | 이름에 `.js`가 있는 파일만 Prettier로 포매팅. 쿼리 꼬리 제거, 파싱 실패 시 원본 복사 | `js/` 또는 `objects/` | `js-pretty/` |

### 7.0 포매터 선택 근거 (wikipedia `index-90ec2e9bbd.js` 기준)
| 포매터 | 결과 줄 수 | 가장 긴 줄 | 판단 |
|---|---|---|---|
| mitmproxy 내장 `beautify` | 적음 | 김 | 들여쓰기만 함 |
| jsbeautifier 1.15.1 | 924 | 504자 | 쉼표 연결식(`a, b, c`)을 한 줄로 남김 |
| **Prettier 3.3.3** | 1516 | 89자 | 쉼표 연결식까지 줄 단위로 분리 → 채택 |

### 7.1 실습 A 단계 계약
| 단계 | 동작 | 성공 판정 |
|---|---|---|
| A-1 | CA 미신뢰 상태로 접속 | DOM에 `mitm-injected` 없음 + gw 로그에 `does not trust` |
| A-2 | `certutil -A -t "C,,"`로 CA 등록 | `certutil -L`에 `lab-mitm-ca` 표시 |
| A-3 | 재접속 | DOM에 `<div id="mitm-injected">` 존재 |
| A-4 | 1번 관점 요약 (호스트에서) | `requests.log` 1줄 이상, `js/`에 파일 존재 |
| A-5 | `openssl s_client -proxy`로 발급자 확인 | issuer에 `mitmproxy` 포함 |
| A-6 | `js-fmt`로 `js/` → `js-pretty/` (호스트에서) | `포매팅 완료: 성공 N, 실패 0` |

### 7.2 실습 B 단계 계약
| 단계 | 동작 | 성공 판정 |
|---|---|---|
| B-1 | 키 기록하며 접속 | `sslkeys.log` 1줄 이상 |
| B-1b | 프록시 없이 발급자 확인 | issuer가 실제 CA |
| B-2 | 키 없이 tshark 분석 | SNI 목록 출력, HTTP 요청 0건 |
| B-3 | 키 넣고 분석 + `--export-objects http` | HTTP 요청 1건 이상, JS 추출 |
| B-4 | `js-fmt`로 `objects/` → `js-pretty/` | `포매팅 완료: 성공 N, 실패 0` |

---

## 8. 산출물 사양 (`out/`)

`out/`은 실행할 때마다 다시 만들어진다. 버전 관리 대상이 아니다.

| 경로 | 형식 | 내용 |
|---|---|---|
| `out/report.md` | Markdown | 요약 표, JS SHA-256 교차 검증, 산출물 안내 |
| `out/lab-a.log`, `out/lab-b.log`, `out/run-all.log` | 텍스트 | 전체 콘솔 로그 |
| `out/certs/` | PEM, P12 | mitmproxy CA. **개인키 포함, 비밀** |
| `out/lab-a/requests.log` | `상태 타입 크기 URL` 한 줄씩 | 1번이 본 응답 전체 |
| `out/lab-a/js/` | 원본 JS | 파일명은 URL의 특수문자를 `_`로 바꾼 것 |
| `out/lab-a/js-index.tsv` | `파일명<TAB>URL` 한 줄씩 | 저장한 JS의 원래 URL. 리포트가 사용 |
| `out/lab-a/js-pretty/`, `out/lab-b/js-pretty/` | 포매팅된 JS | 읽기용 사본. 해시 비교에는 쓰지 않음 |
| `out/lab-a/page-untrusted.html` | HTML | Chrome 인증서 오류 페이지 |
| `out/lab-a/page-trusted.html` | HTML | 주입 태그가 포함된 실제 페이지 DOM |
| `out/lab-a/issuer.txt` | `issuer=...` | 2번이 본 발급자 (mitmproxy) |
| `out/lab-b/capture.pcap` | pcap | 443, 53 포트 캡처 |
| `out/lab-b/sslkeys.log` | NSS Key Log | 세션 키. **비밀** |
| `out/lab-b/objects/` | 원본 파일 | tshark가 복원한 HTTP 객체 |
| `out/lab-b/page.html` | HTML | 2번이 받은 DOM |
| `out/lab-b/issuer.txt` | `issuer=...` | 2번이 본 발급자 (실제 CA) |

---

## 9. 수락 기준과 검증 결과

검증 일시: 2026-12-01, 대상 `https://www.wikipedia.org/`, 명령 `bash run-all.sh`

| ID | 기준 | 결과 | 근거 |
|---|---|---|---|
| FR-A1 | 2번은 internal 네트워크에만 연결 | 통과 | compose 정의 |
| FR-A2 | 미신뢰 시 실패 + 로그 | 통과 | `Client TLS handshake failed. The client does not trust the proxy's certificate for www.wikipedia.org` |
| FR-A3 | 신뢰 후 성공 | 통과 | DOM 123,293 bytes |
| FR-A4 | 기록과 JS 저장 | 통과 | 요청 16건, JS 2개 |
| FR-A5 | HTML 수정이 DOM에 반영 | 통과 | `<div id="mitm-injected">INJECTED BY 1st CONTAINER</div>` |
| FR-A6 | 발급자로 탐지 | 통과 | `issuer=CN=mitmproxy, O=mitmproxy` |
| FR-B1 | 캡처 | 통과 | 1,484 패킷 |
| FR-B2 | 키 기록 | 통과 | 37줄 |
| FR-B3 | 키 없이 0건 | 통과 | SNI 7개 도메인만 보임, HTTP 요청 0건 |
| FR-B4 | 키 넣고 복원 | 통과 | 요청 16건, JS 2개 |
| FR-B6 | 실제 CA | 통과 | `issuer=C=US, O=Let's Encrypt, CN=YE2` |
| FR-C3 | JS 해시 일치 | 통과 | `index-90ec2e9bbd.js` da7d8eb7d0e13e41, `gt-ie9-507b16b6be.js` b6095c067391ecb2 (A, B 동일) |
| FR-C5 | 컨테이너 정리 | 통과 | 실행 후 `docker ps -a`에 packet 컨테이너 없음 |

### 재검증 (2026-12-03, 내용 해시 매칭 적용 후)

| 대상 | A 요청 / B 요청 | JS (A / B) | JS 일치 | 주입 | 발급자 A / B |
|---|---|---|---|---|---|
| `https://ghwo6.github.io/B01-01/` (기본값) | 38 / 29 | 4 / 4 | 4/4 O | 성공 | mitmproxy / Let's Encrypt YR1 |
| `https://www.wikipedia.org/` (회귀) | 16 / 16 | 2 / 2 | 2/2 O | 성공 | mitmproxy / Let's Encrypt YE2 |

FR-C6 (2026-12-03, 기본 URL): A, B 각각 포매팅 성공 4, 실패 0. 예: `free.min.js` 0줄(개행 없음) → 20,187줄. 포매팅 후에도 JS 일치 4/4 O 유지.

---

## 10. 제약과 알려진 이슈

| 구분 | 내용 | 대응 |
|---|---|---|
| 브라우저 노이즈 | Chromium이 `accounts.google.com`, 맞춤법 사전(`*.gvt1.com`) 등을 스스로 요청 | 의도적으로 남김. 브라우저 백그라운드 통신 관찰 자료 |
| HTML 주입 조건 | `text/html`이고 `</body>`가 있을 때만 주입 | 다른 사이트에서 A-3이 "주입 태그 없음"일 수 있음 |
| NSS DB 생성 | A-1에서 Chromium이 DB를 먼저 만들면 `certutil -N`이 비밀번호 대기로 무한 루프 | DB가 있으면 `-N` 생략 |
| TTY | `docker compose run`에 TTY가 붙으면 certutil 등이 입력 대기 | 모든 `run`에 `-T` |
| 캡처 타이밍 | 2번이 tcpdump 시작 전에 접속하면 첫 연결이 빠질 수 있음 | client 시작 시 `sleep 2` |
| 리포트 파일 매칭 (해결, 2026-12-03) | 예전에는 파일명 끝부분으로 매칭해서 `?token=` 같은 쿼리가 있는 URL이 잘못 매칭됨 (실제로는 같은 파일인데 X) | 내용 해시로 매칭하도록 변경 |
| 실행 셸 | Windows PowerShell에서 `bash`는 WSL bash를 실행 → WSL에 Docker 연동이 없으면 실패 | Git Bash로 실행 (USAGE 5장) |
| Git Bash 경로 변환 | `docker compose run ... /out/x` 인자가 `C:/Program Files/Git/out/x`로 바뀜 | 해당 명령에 `MSYS_NO_PATHCONV=1` |
| 요청 수 차이 | A와 B의 요청 수가 다를 수 있음 (예: 38 vs 29) | 정상. 브라우저 백그라운드 요청과 캐시 차이. JS 일치로 판정 |
| HTTP/3 | QUIC은 프록시와 캡처 필터를 우회 | `--disable-quic` |
| 피닝, HSTS preload | 일부 앱이나 도메인은 실습 A가 실패할 수 있음 | 범위 밖 |

---

## 11. 보안과 윤리

- 대상은 **자기 컨테이너의 자기 트래픽**뿐이다. 남의 트래픽에 쓰면 통신비밀보호법 위반이다.
- `out/certs/`(CA 개인키)와 `out/lab-b/sslkeys.log`(세션 키)는 비밀 정보다. 공유하거나 커밋하지 않는다.
- mitmproxy CA를 호스트 PC나 실제 브라우저에 설치하지 않는다.

---

## 12. 향후 과제 (백로그)

| 우선순위 | 항목 |
|---|---|
| 중 | mitmweb UI 모드 (127.0.0.1:8081)로 실시간 관찰 |
| 중 | 인증서 피닝 데모: 피닝한 클라이언트가 실습 A에서 실패하는 것을 보이기 |
| 하 | ECH(Encrypted Client Hello) 지원 사이트로 SNI 숨김 비교 |
| 하 | DoH를 켜서 B-2의 DNS 노출 비교 |
