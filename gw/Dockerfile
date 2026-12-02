FROM alpine:3.20
RUN apk add --no-cache tcpdump tshark bash file
COPY analyze.sh /usr/local/bin/
RUN sed -i 's/\r$//' /usr/local/bin/analyze.sh && chmod +x /usr/local/bin/analyze.sh
