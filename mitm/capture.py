# 1번(mitm-gw)에서 동작하는 mitmproxy 애드온
# - 모든 요청 기록, JS 응답 본문 저장, HTML에 표식 태그 삽입(수정도 가능함을 보여주기 위함)
import os
import re

from mitmproxy import http

OUT = "/out"
JS_DIR = os.path.join(OUT, "js")
os.makedirs(JS_DIR, exist_ok=True)
LOG = os.path.join(OUT, "requests.log")
open(LOG, "w").close()
JS_INDEX = os.path.join(OUT, "js-index.tsv")
open(JS_INDEX, "w").close()


def response(flow: http.HTTPFlow):
    ct = flow.response.headers.get("content-type", "").split(";")[0]
    url = flow.request.pretty_url
    with open(LOG, "a") as f:
        f.write(f"{flow.response.status_code} {ct:28} {len(flow.response.content or b''):>8}B  {url}\n")

    if "javascript" in ct or url.split("?")[0].endswith(".js"):
        name = re.sub(r"[^A-Za-z0-9._-]", "_", url.split("//", 1)[-1])[:150]
        with open(os.path.join(JS_DIR, name), "wb") as f:
            f.write(flow.response.content or b"")
        # 리포트에서 원래 URL을 보여주기 위한 색인 (저장 파일명 <TAB> URL)
        with open(JS_INDEX, "a") as f:
            f.write(f"{name}\t{url}\n")

    if ct == "text/html" and flow.response.text and "</body>" in flow.response.text:
        flow.response.text = flow.response.text.replace(
            "</body>", '<div id="mitm-injected">INJECTED BY 1st CONTAINER</div></body>', 1)
