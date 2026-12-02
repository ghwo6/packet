# 대화형 실습용 2번 브라우저: 웹 화면(Selkies, 포트 3000)으로 조작하는 Chromium
# 원본 이미지에 certutil이 없어서 libnss3-tools를 추가하고, CA 등록용 시작 스크립트를 넣는다
FROM linuxserver/chromium:b8f70cfa-ls65
RUN apt-get update \
 && apt-get install -y --no-install-recommends libnss3-tools \
 && rm -rf /var/lib/apt/lists/*
COPY init-ca.sh /custom-cont-init.d/50-lab-ca
RUN sed -i 's/\r$//' /custom-cont-init.d/50-lab-ca && chmod 755 /custom-cont-init.d/50-lab-ca
