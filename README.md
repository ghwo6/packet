# HTTPS 감청 실습: 컨테이너 2개로 보는 TLS의 한계

브라우저 컨테이너(2번)의 트래픽을 통신 담당 컨테이너(1번)가 가로챌 때,
**1번이 HTTPS 안의 내용(HTML, JS)을 볼 수 있는가?** 를 직접 확인하는 실습입니다.

> **결론**
> 1번 혼자서는 볼 수 없습니다. TLS 자체는 뚫리지 않습니다.
> 2번(브라우저)이 협조하면 볼 수 있습니다. 협조 방법은 둘 중 하나입니다.
> - 1번이 만든 CA 인증서를 신뢰하기 (실습 A)
> - 세션 키를 넘겨주기 (실습 B)
>
> 즉, TLS의 약점은 암호 알고리즘이 아니라 **끝점(endpoint)과 신뢰 설정**입니다.

## 구성

```
실습 A: mitmproxy                          실습 B: SSLKEYLOGFILE
┌──────────────┐                           ┌───────────────────────────────┐
│ 2번 브라우저   │ (internal 네트워크,        │ keylog-gw (1번)                │
│ mitm-client  │  인터넷 직접 접근 불가)     │  tcpdump 로 전부 캡처           │
└──────┬───────┘                           │  ┌─────────────────────────┐  │
       │ HTTP 프록시                         │  │ keylog-client (2번)      │  │
┌──────▼───────┐                           │  │ 같은 네트워크 스택 공유     │  │
│ 1번 mitm-gw   │──── TLS ──── 서버          │  │ SSLKEYLOGFILE → 키 기록   │  │
│ TLS 종료/재생성 │                           │  └─────────────────────────┘  │
└──────────────┘                           └──────────── TLS ──── 서버 ─────┘
 2번↔1번, 1번↔서버: TLS 2개                   2번↔서버: TLS 1개 (1번은 지켜만 봄)
```

| | 실습 A: mitmproxy | 실습 B: SSLKEYLOGFILE |
|---|---|---|
| 2번이 1번에게 주는 것 | "1번의 CA를 믿는다"는 신뢰 설정 | 연결마다 생기는 세션 키 |
| 1번의 역할 | 능동적 중간자 (연결을 끊고 다시 맺음) | 수동적 관찰자 (도청) |
| 보기 | 가능 (실시간) | 가능 (캡처 후 복호화) |
| **수정** | **가능** | 불가 |
| 2번이 감청을 눈치챌 수 있나 | 있음 (인증서 발급자가 달라짐) | 없음 (실제 인증서 그대로) |
| 현실의 예 | 회사 SSL 인스펙션 장비, 가짜 루트 CA를 심는 악성코드 | Wireshark로 하는 개발/디버깅 |

## 문서

| 문서 | 읽는 사람 | 내용 |
|---|---|---|
| [docs/USAGE.md](docs/USAGE.md) | 사용자 | 설치, 실행, 결과 읽기, 응용, 문제 해결 |
| [docs/SPEC.md](docs/SPEC.md) | 사용자, 개발자 | PRD/사양서: 목적, 요구사항, 아키텍처, 산출물, 수락 기준 |
| [docs/lab-a-mitmproxy.md](docs/lab-a-mitmproxy.md) | 학습자 | 실습 A 원리와 방어 |
| [docs/lab-b-sslkeylog.md](docs/lab-b-sslkeylog.md) | 학습자 | 실습 B 원리와 방어 |
| [AGENTS.md](AGENTS.md) | AI 에이전트 | 명령, 불변 조건, 함정, 검증 방법 (CLAUDE.md가 이 파일을 불러옴) |

## 빠른 시작

준비물은 Docker Desktop 하나입니다. Windows라면 Git Bash에서 실행하세요.

```bash
bash run-all.sh                        # A + B 실행 후 out/report.md 생성
bash run-all.sh https://example.com    # 대상 URL 변경

bash run-lab-a.sh [URL]                # 실습 A만
bash run-lab-b.sh [URL]                # 실습 B만
```

처음 실행할 때는 이미지를 받고 빌드하느라 몇 분 걸립니다. 브라우저 이미지가 약 900MB입니다.

## 파일 구조

```
README.md               이 문서
AGENTS.md               AI 에이전트용 작업 가이드
CLAUDE.md               Claude Code용 (AGENTS.md를 불러옴)
docs/                   USAGE, SPEC, 실습 A/B 설명
docker-compose.yml      서비스 정의 (profile a / b)
run-all.sh              전체 실행 + 비교 리포트
run-lab-a.sh            실습 A 실행
run-lab-b.sh            실습 B 실행
client/                 2번: Alpine + headless Chromium
  run-mitm.sh             실습 A 시나리오 (미신뢰 → CA 등록 → 재접속 → 탐지)
  run-keylog.sh           실습 B 시나리오 (세션 키 기록하며 접속)
gw/                     실습 B 1번: tcpdump + tshark
  analyze.sh              키 없이 / 키 넣고 복호화 비교
mitm/capture.py         실습 A 1번: mitmproxy 애드온 (기록, JS 저장, HTML 주입)
fmt/                    JS 포매터 (Prettier). 원본 옆에 js-pretty/ 사본 생성
out/                    실행 결과 (실행할 때마다 덮어씀)
  report.md               비교 리포트
  certs/                  mitmproxy CA (실습용. 절대 실제 PC에 설치하지 말 것)
  lab-a/                  requests.log, js/, page-*.html, issuer.txt
  lab-b/                  capture.pcap, sslkeys.log, objects/, issuer.txt
```

## 주의

- 이 실습은 **자기 컨테이너, 자기 브라우저, 자기 트래픽**만 대상으로 합니다.
  다른 사람의 통신에 같은 기법을 쓰면 통신비밀보호법 등에 따라 불법입니다.
- `out/certs/`의 CA 개인키를 가진 사람은 그 CA를 신뢰하는 모든 기기의 HTTPS를 가로챌 수 있습니다.
  호스트 PC나 실제 브라우저에 설치하지 마세요.
- `out/lab-b/sslkeys.log`도 비밀 정보입니다. 이 파일이 있으면 캡처한 세션을 복호화할 수 있습니다.
