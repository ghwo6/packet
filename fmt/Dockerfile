FROM node:22.11.0-alpine
RUN npm install -g --no-audit --no-fund prettier@3.3.3
COPY format.sh /usr/local/bin/
RUN sed -i 's/\r$//' /usr/local/bin/format.sh && chmod +x /usr/local/bin/format.sh
