# 대화형 실습 A용 mitmproxy 애드온 (mitmweb에서 사용)
# - requests.log : 모든 요청 한 줄 요약 (URL 쿼리의 민감한 값은 마스킹)
# - auth.log     : 쿠키, Authorization, 로그인 폼/JSON 등 인증 관련 정보 (값은 모두 마스킹)
# - js/          : JS 응답 원본 + js-index.tsv
# - bodies/      : (선택) SAVE_BODIES=1일 때만 응답 본문 원본 + bodies-index.tsv
# 원문(비밀번호, 쿠키 값)은 requests.log, auth.log에 쓰지 않는다. 원문은 mitmweb 화면(메모리)에서만 볼 수 있다.
# 단, bodies/는 응답 본문 '원문'이다 (로그인 후 페이지, 토큰이 든 JSON 등). 그래서 기본은 꺼져 있고,
# live-stop.sh가 --keep-bodies 없이는 지운다.
# 자동 실습용 capture.py와 달리 HTML을 수정(주입)하지 않는다: 실제 로그인 사이트를 망가뜨리지 않기 위함.
import itertools
import json
import mimetypes
import os
import re
import time
from urllib.parse import parse_qsl, urlsplit, urlunsplit

from mitmproxy import http

OUT = "/out"
JS_DIR = os.path.join(OUT, "js")
os.makedirs(JS_DIR, exist_ok=True)
REQ_LOG = os.path.join(OUT, "requests.log")
AUTH_LOG = os.path.join(OUT, "auth.log")
JS_INDEX = os.path.join(OUT, "js-index.tsv")

# 값이 비밀일 가능성이 높은 키 이름
SENSITIVE = re.compile(
    r"pass|pwd|token|secret|session|sess|sid|auth|otp|code|key|csrf|xsrf|jwt|cred|signature|sig$|ticket",
    re.I,
)


def mask(v: str) -> str:
    return f"***({len(v)})"


def mask_query(url: str) -> str:
    parts = urlsplit(url)
    if not parts.query:
        return url
    q = "&".join(
        f"{k}={mask(v) if SENSITIVE.search(k) else v}" for k, v in parse_qsl(parts.query, keep_blank_values=True)
    )
    return urlunsplit(parts._replace(query=q))


def mask_cookie_header(value: str) -> str:
    # 쿠키는 이름과 상관없이 모든 값을 가린다 (어떤 쿠키가 세션인지 알 수 없으므로)
    crumbs = []
    for c in value.split(";"):
        if "=" in c:
            k, v = c.strip().split("=", 1)
            crumbs.append(f"{k}={mask(v)}")
    return "; ".join(crumbs)


def body_fields(req: http.Request):
    """폼/JSON 본문의 (키, 마스킹된 값) 목록. 민감한 키만 가리고 나머지 값은 길이만 보여 준다."""
    ct = req.headers.get("content-type", "")
    out = []
    try:
        if "application/x-www-form-urlencoded" in ct:
            pairs = parse_qsl(req.get_text(strict=False) or "", keep_blank_values=True)
        elif "json" in ct:
            data = json.loads(req.get_text(strict=False) or "null")
            pairs = list(data.items()) if isinstance(data, dict) else []
        else:
            return out
    except Exception:
        return out
    for k, v in pairs:
        v = v if isinstance(v, str) else json.dumps(v, ensure_ascii=False)
        out.append(f"{k}={mask(v)}" if SENSITIVE.search(str(k)) else f"{k}=({len(v)}자)")
    return out


for p in (REQ_LOG, AUTH_LOG, JS_INDEX):
    open(p, "a").close()

# ---- (선택) 응답 본문 저장 ----
# SAVE_BODIES=1     : 켜기 (기본 0 = 저장 안 함)
# SAVE_DOMAIN=a,b   : 이 도메인과 그 하위 도메인만 (비우면 전부. 광고/트래커까지 쌓이므로 지정 권장)
# SAVE_TYPES=x,y    : Content-Type 앞부분 일치 (예: text/html,application/json,image/). 비우면 전부
# SAVE_MAX_MB=20    : 이보다 큰 본문은 저장하지 않고 색인에만 기록
SAVE = os.environ.get("SAVE_BODIES", "0").strip() == "1"
SAVE_DOMAINS = [d.strip().lower().lstrip(".") for d in os.environ.get("SAVE_DOMAIN", "").split(",") if d.strip()]
SAVE_TYPES = [t.strip().lower() for t in os.environ.get("SAVE_TYPES", "").split(",") if t.strip()]
SAVE_MAX = int(float(os.environ.get("SAVE_MAX_MB", "20") or 20) * 1024 * 1024)
BODY_DIR = os.path.join(OUT, "bodies")
BODY_INDEX = os.path.join(OUT, "bodies-index.tsv")   # 파일명 <TAB> Content-Type <TAB> 크기 <TAB> URL(쿼리 마스킹)
_seq = itertools.count(1)
if SAVE:
    os.makedirs(BODY_DIR, exist_ok=True)
    open(BODY_INDEX, "a").close()

EXT = {"application/javascript": ".js", "text/javascript": ".js", "application/x-javascript": ".js",
       "image/jpeg": ".jpg", "text/plain": ".txt", "application/json": ".json", "image/svg+xml": ".svg"}


def want_body(host: str, ct: str) -> bool:
    host = host.lower()
    if SAVE_DOMAINS and not any(host == d or host.endswith("." + d) for d in SAVE_DOMAINS):
        return False
    if SAVE_TYPES and not any(ct.startswith(t) for t in SAVE_TYPES):
        return False
    return True


def save_body(flow: http.HTTPFlow, ct: str, url: str):
    try:
        data = flow.response.content or b""          # gzip/br 등은 풀린 상태
    except ValueError:
        data = flow.response.raw_content or b""      # 압축 해제 실패 시 받은 그대로
    if not data:
        return
    if len(data) > SAVE_MAX:
        name = f"(건너뜀: {SAVE_MAX // 1048576}MB 초과)"
    else:
        ext = EXT.get(ct) or mimetypes.guess_extension(ct or "") or ".bin"
        stem = re.sub(r"[^A-Za-z0-9._-]", "_", flow.request.host + flow.request.path.split("?")[0])[:100].rstrip("_.")
        name = f"{next(_seq):05d}_{stem}{ext}"
        with open(os.path.join(BODY_DIR, name), "wb") as f:
            f.write(data)
    with open(BODY_INDEX, "a", encoding="utf-8") as f:
        f.write(f"{name}\t{ct or '-'}\t{len(data)}\t{url}\n")


def response(flow: http.HTTPFlow):
    req, resp = flow.request, flow.response
    now = time.strftime("%H:%M:%S")
    ct = resp.headers.get("content-type", "").split(";")[0]
    url = mask_query(req.pretty_url)

    with open(REQ_LOG, "a", encoding="utf-8") as f:
        f.write(f"{now} {req.method:6} {resp.status_code} {ct:28} {len(resp.content or b''):>8}B  {url}\n")

    lines = []
    if "cookie" in req.headers:
        lines.append(f"  요청 Cookie: {mask_cookie_header(req.headers['cookie'])}")
    if "authorization" in req.headers:
        scheme, _, cred = req.headers["authorization"].partition(" ")
        lines.append(f"  요청 Authorization: {scheme} {mask(cred)}")
    fields = body_fields(req)
    if fields:
        lines.append(f"  요청 본문: {', '.join(fields)}")
    for sc in resp.headers.get_all("set-cookie"):
        name, _, rest = sc.partition("=")
        val, _, attrs = rest.partition(";")
        lines.append(f"  응답 Set-Cookie: {name}={mask(val)};{attrs}")
    if lines:
        with open(AUTH_LOG, "a", encoding="utf-8") as f:
            f.write(f"{now} {req.method} {resp.status_code} {url}\n" + "\n".join(lines) + "\n")

    if "javascript" in ct or req.path.split("?")[0].endswith(".js"):
        name = re.sub(r"[^A-Za-z0-9._-]", "_", req.pretty_url.split("//", 1)[-1].split("?")[0])[:150]
        with open(os.path.join(JS_DIR, name), "wb") as f:
            f.write(resp.content or b"")
        with open(JS_INDEX, "a", encoding="utf-8") as f:
            f.write(f"{name}\t{url}\n")

    if SAVE and want_body(req.host, ct):
        save_body(flow, ct, url)
