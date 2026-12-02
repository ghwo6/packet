FROM alpine:3.20
RUN apk add --no-cache tcpdump tshark bash file
COPY analyze.sh live-analyze.sh /usr/local/bin/
RUN sed -i 's/\r$//' /usr/local/bin/analyze.sh /usr/local/bin/live-analyze.sh \
 && chmod +x /usr/local/bin/analyze.sh /usr/local/bin/live-analyze.sh
