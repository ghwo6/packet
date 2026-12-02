# 실습 B: SSLKEYLOGFILE, 세션 키 공유를 통한 수동 복호화

## 한 줄 요약

1번은 암호화된 패킷을 **캡처만** 합니다. 2번 브라우저가 세션 키를 파일로 남겨 주면,
1번은 그 키로 캡처를 **나중에 복호화**합니다. 보기만 가능하고 수정은 할 수 없습니다.

## 원리

```
2번 브라우저 ═══════ TLS (진짜 서버 인증서) ═══════> www.wikipedia.org
     │                    │
     │ SSLKEYLOGFILE      │ tcpdump (1번)
     ▼                    ▼
 sslkeys.log  ──────>  capture.pcap  ──tshark + 키──>  HTTP/2 평문, JS 파일
```

- 요즘 TLS(TLS 1.3, ECDHE)는 **Forward Secrecy**를 씁니다.
  연결마다 임시 키를 만들어 쓰고 버리기 때문에, **서버 개인키를 훔쳐도 지난 트래픽은 복호화할 수 없습니다.**
- 그래서 복호화하려면 그 연결의 **세션 키** 자체가 필요합니다.
- Chrome, Firefox, curl 등은 `SSLKEYLOGFILE` 환경변수가 있으면 세션 키를 [NSS Key Log 형식](https://firefox-source-docs.mozilla.org/security/nss/legacy/key_log_format/index.html)으로 그 파일에 기록합니다.

```
CLIENT_HANDSHAKE_TRAFFIC_SECRET <client_random> <secret>
SERVER_HANDSHAKE_TRAFFIC_SECRET <client_random> <secret>
CLIENT_TRAFFIC_SECRET_0         <client_random> <secret>
SERVER_TRAFFIC_SECRET_0         <client_random> <secret>
```

`client_random`으로 캡처 속 어느 연결의 키인지 매칭합니다.

## 컨테이너 구성

- `keylog-gw` (1번): `tcpdump -i any -w capture.pcap 'port 443 or port 53'`
- `keylog-client` (2번): `network_mode: service:keylog-gw`로 1번의 **네트워크 스택을 공유**합니다.
  그래서 2번의 모든 패킷이 1번의 인터페이스를 지나갑니다.
- `keylog-analyze`: 1번과 같은 이미지를 `network_mode: none`으로 띄웁니다. 인터넷 없이 캡처 파일만 분석합니다.
- 두 컨테이너는 `out/lab-b/` 볼륨을 공유합니다. 2번이 여기에 `sslkeys.log`를 쓰는 것이 "정보 제공"입니다.

## 실습 단계

| 단계 | 내용 | 확인 포인트 |
|---|---|---|
| B-1 | 2번이 `SSLKEYLOGFILE`을 켜고 접속 (`client/run-keylog.sh`) | 키 파일에 수십 줄 기록 |
| B-1b | 2번이 받은 인증서 발급자 확인 | 실제 CA 그대로 → 2번은 감청 사실을 알 수 없음 |
| B-2 | 키 **없이** 분석 (`gw/analyze.sh`) | 도메인(SNI)만 보임, HTTP 요청 **0건** |
| B-3 | 키를 **넣고** 분석 | HTTP/2 요청 전체 복원, JS 파일 추출 |

## 실제 실행 결과 (wikipedia.org)

```
=== [B-1] SSLKEYLOGFILE=/out/sslkeys.log 로 https://www.wikipedia.org/ 접속 ===
기록된 세션 키 줄 수: 37
CLIENT_HANDSHAKE_TRAFFIC_SECRET 5467891102ddf25709acda19ba93f31b028bf464387c38654bd9ec739d...

=== [B-1b] (비교) 2번이 받은 www.wikipedia.org 인증서 발급자 ===
받은 인증서 issuer=C=US, O=Let's Encrypt, CN=YE2
결과: 실제 CA 발급 인증서 그대로 -> 2번 입장에서는 감청 여부를 알 수 없음

캡처 패킷 수: 1286

=== [B-2] 키 없이 분석 (1번 혼자) ===
- 보이는 도메인(SNI):
    accounts.google.com
    en.wikipedia.org
    upload.wikimedia.org
    www.wikipedia.org
    ...
- 복호화된 HTTP 요청 수: 0

=== [B-3] 2번이 준 세션 키로 복호화 ===
- 복호화된 HTTP 요청 수: 16
    www.wikipedia.org/
    www.wikipedia.org/portal/wikipedia.org/assets/js/index-90ec2e9bbd.js
    www.wikipedia.org/portal/wikipedia.org/assets/js/gt-ie9-507b16b6be.js
    ...
- 그중 JS 파일:
    gt-ie9-507b16b6be.js (580 bytes)
    index-90ec2e9bbd.js (27785 bytes)
```

실습 A에서 뽑은 JS와 크기가 같습니다. `out/report.md`에서 SHA-256 해시로 동일한지 교차 검증합니다.

## 키 없이도 새는 정보 (메타데이터)

B-2에서 보듯, TLS는 **내용**을 숨기지만 다음은 그대로 노출됩니다.

- **SNI**: 접속하는 도메인 이름. ClientHello에 평문으로 실립니다. ECH(Encrypted Client Hello)가 이것을 가리려는 기술입니다.
- **DNS 질의**: 일반 DNS(53번 포트)를 쓰면 도메인이 보입니다. DoH/DoT로 숨길 수 있습니다.
- **IP, 패킷 크기, 타이밍**: 어떤 페이지를 봤는지 트래픽 패턴으로 추정하는 공격(website fingerprinting)이 가능합니다.

## Wireshark GUI로 보기

1. `out/lab-b/capture.pcap`을 Wireshark로 엽니다.
2. 편집 → 설정 → Protocols → TLS → **(Pre)-Master-Secret log filename**에 `out/lab-b/sslkeys.log`를 지정합니다.
3. 필터에 `http2`를 입력합니다. 키 지정 전에는 비어 있고, 지정 후에는 요청과 응답이 보입니다.
4. 파일 → 객체 내보내기 → HTTP에서 JS, 이미지 등을 저장할 수 있습니다.

## 방어 관점

| 위협 | 설명 |
|---|---|
| `SSLKEYLOGFILE`이 설정된 PC | 악성코드가 사용자 환경변수에 이 값을 설정해 두면, 이후 모든 브라우저 TLS 키가 파일로 샙니다. 정기적으로 환경변수를 점검하세요 |
| 키 파일 유출 | 캡처본과 키 파일이 같이 유출되면 과거 트래픽이 전부 복호화됩니다 |
| 탐지 어려움 | 실습 A와 달리 인증서가 정상이라 브라우저 쪽에서는 전혀 티가 나지 않습니다 |

## 직접 더 해보기

```bash
bash run-lab-b.sh https://example.com

# 특정 요청의 헤더 전체 보기
docker compose --profile b run --rm -T --entrypoint tshark keylog-analyze \
  -r /out/capture.pcap -o tls.keylog_file:/out/sslkeys.log -Y http2.headers -V | less
```
