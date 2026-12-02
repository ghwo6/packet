FROM alpine:3.20
RUN apk add --no-cache chromium nss-tools bash ca-certificates openssl
COPY run-mitm.sh run-keylog.sh /usr/local/bin/
RUN sed -i 's/\r$//' /usr/local/bin/*.sh && chmod +x /usr/local/bin/*.sh
