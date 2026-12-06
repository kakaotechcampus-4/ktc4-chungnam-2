# 운영 기동 가드(backend/common/settings.py, #1210)는 localhost가 아닌 DB에 TLS를 요구한다.
# 같은 서버의 DB 컨테이너라 자체 서명 인증서로 TLS를 켠다(sslmode=require는 암호화만 하고 발급자는 검사하지 않는다).
FROM postgis/postgis:17-3.5-alpine
RUN apk add --no-cache openssl \
 && mkdir -p /etc/pingo-ssl \
 && openssl req -new -x509 -days 3650 -nodes -subj "/CN=db" \
      -keyout /etc/pingo-ssl/server.key -out /etc/pingo-ssl/server.crt \
 && chown -R postgres:postgres /etc/pingo-ssl \
 && chmod 600 /etc/pingo-ssl/server.key
