# 실습 A: mitmproxy, 신뢰를 이용한 중간자

## 한 줄 요약

1번이 **가짜 인증서**를 즉석에서 만들어 2번에게 보여줍니다.
2번이 그 인증서를 서명한 CA를 신뢰하면, 1번은 HTTPS를 **보고 고칠 수** 있습니다.

## 원리

```
2번 브라우저 ──TLS①──> 1번 mitmproxy ──TLS②──> www.wikipedia.org
               │                         │
     "wikipedia.org" 인증서를        진짜 wikipedia 인증서를
     mitmproxy CA가 즉석 서명        정상적으로 검증
               │
     2번이 이 CA를 신뢰하면 → 통과
     신뢰하지 않으면 → 인증서 오류
```

1. 2번이 `CONNECT www.wikipedia.org:443`을 1번(프록시)에게 보냅니다.
2. 1번은 진짜 서버와 TLS②를 맺습니다.
3. 동시에 1번은 `www.wikipedia.org`용 인증서를 **자기 CA로 서명해서** 2번과 TLS①을 맺습니다.
4. 1번은 TLS①과 TLS② 사이에서 평문을 그대로 들고 있게 됩니다. 그래서 기록, 저장, 수정이 모두 가능합니다.

핵심은 3번입니다. 브라우저는 신뢰 목록에 있는 CA가 서명한 인증서만 받아들입니다.
그래서 **2번의 신뢰 목록에 1번의 CA를 넣는 것**이 바로 "2번이 정보를 제공하는" 행위입니다.

## 실습 단계 (`client/run-mitm.sh`)

| 단계 | 내용 | 확인 포인트 |
|---|---|---|
| A-1 | CA를 신뢰하지 않은 상태로 접속 | 1번 로그에 `The client does not trust the proxy's certificate`가 남음. 2번은 Chrome 오류 페이지를 받음 |
| A-2 | `certutil`로 mitmproxy CA를 Chromium NSS DB에 신뢰 등록 | `lab-mitm-ca  C,,` 출력 |
| A-3 | 같은 주소 재접속 | 정상 로드. 1번이 주입한 `<div id="mitm-injected">`가 2번의 DOM 안에 존재 |
| A-4 | 1번이 본 것 정리 (`run-lab-a.sh`) | `out/lab-a/requests.log`에 요청 전체, `out/lab-a/js/`에 JS 원문 저장 |
| A-5 | (방어) 2번에서 인증서 발급자 확인 | 발급자가 실제 CA가 아니라 `mitmproxy`로 나옴 → 탐지 가능 |

## 실제 실행 결과 (wikipedia.org)

```
=== [A-1] mitm CA를 신뢰하지 않은 상태로 https://www.wikipedia.org/ 접속 ===
결과: 인증서 오류로 로드 실패 (Chrome 오류 페이지만 받음) -> 1번 혼자서는 TLS를 못 품

[1번 로그]
Client TLS handshake failed. The client does not trust the proxy's certificate for www.wikipedia.org

=== [A-3] 같은 주소 재접속 ===
결과: 1번이 HTML에 몰래 넣은 태그가 2번 브라우저 DOM에 존재 -> 보기 + 수정 모두 가능
<div id="mitm-injected">INJECTED BY 1st CONTAINER</div>

=== [A-4] 1번(mitm-gw)이 본 것 ===
- 가로챈 요청 수: 16
    200 text/html             122259B  https://www.wikipedia.org/
    200 text/javascript        27785B  https://www.wikipedia.org/portal/.../index-90ec2e9bbd.js
    200 text/javascript          580B  https://www.wikipedia.org/portal/.../gt-ie9-507b16b6be.js
    ...

=== [A-5] (방어) 2번 입장에서 MITM 탐지: www.wikipedia.org 인증서 발급자 확인 ===
받은 인증서 issuer=CN=mitmproxy, O=mitmproxy
결과: 발급자가 실제 CA가 아니라 mitmproxy -> 중간자 존재 탐지 가능
```

실습 B에서 같은 사이트의 발급자는 `O=Let's Encrypt, CN=YE2`(실제 CA)입니다.

## 1번의 애드온 (`mitm/capture.py`)

mitmproxy는 응답마다 `response(flow)` 함수를 호출합니다. 이 실습의 애드온은 세 가지를 합니다.

- **기록**: 상태코드, Content-Type, 크기, URL을 `requests.log`에 남깁니다.
- **JS 저장**: `javascript` 타입 응답의 본문을 `js/` 폴더에 저장합니다.
- **수정**: `text/html`의 `</body>` 앞에 표식 태그를 넣습니다.
  같은 자리에 `<script>`를 넣으면 악성 스크립트 주입이 됩니다. 실습 A가 위험한 이유가 바로 이것입니다.

## 관찰 포인트

- **브라우저의 백그라운드 통신**: 사용자가 wikipedia만 열었는데도 `accounts.google.com`, 맞춤법 사전(`*.gvt1.com`), `gstatic.com/generate_204` 등의 요청이 함께 잡힙니다.
- **CA 미신뢰여도 새는 정보**: TLS가 실패해도 1번은 `CONNECT` 요청으로 2번이 어느 도메인에 가려 했는지 압니다.
- **HTTP는 그냥 보임**: `generate_204`처럼 평문 HTTP 요청은 CA 신뢰와 상관없이 처음부터 보입니다.

## 방어 관점

| 방어 수단 | 효과 |
|---|---|
| 신뢰 루트 CA 목록 점검 | 모르는 CA(예: `mitmproxy`)가 등록돼 있으면 감청 가능 상태. Windows는 `certmgr.msc`에서 확인 |
| 인증서 발급자 확인 (A-5) | 발급자가 이상하면 중간자 의심 |
| 인증서 피닝 (모바일 앱 등) | 앱이 특정 인증서/공개키만 받아들이므로 CA를 추가해도 감청 실패 |
| Certificate Transparency | 공개 CA의 오발급은 탐지되지만, 로컬에서 추가한 CA는 대상이 아님 |

## 직접 더 해보기

```bash
bash run-lab-a.sh https://example.com     # 다른 사이트

# 대화형으로 보고 싶으면: mitmdump 대신 mitmweb을 쓰고 8081 포트를 열면 웹 UI로 볼 수 있음
#   command: mitmweb --web-host 0.0.0.0 --listen-port 8080 --set confdir=/certs -s /addon/capture.py
#   ports: ["127.0.0.1:8081:8081"]
```
