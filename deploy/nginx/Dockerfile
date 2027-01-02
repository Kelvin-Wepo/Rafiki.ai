FROM nginx:1.27-alpine

RUN apk add --no-cache gettext

COPY deploy/nginx/entrypoint.sh /usr/local/bin/rafiki-nginx-entrypoint.sh
COPY deploy/nginx/ip-http.conf /etc/nginx/templates/ip-http.conf
COPY deploy/nginx/http-app.conf.template /etc/nginx/templates/http-app.conf.template
COPY deploy/nginx/http-redirect.conf.template /etc/nginx/templates/http-redirect.conf.template
COPY deploy/nginx/https.conf.template /etc/nginx/templates/https.conf.template
COPY deploy/nginx/snippets/ /etc/nginx/snippets/
COPY deploy/nginx/gzip.conf /etc/nginx/conf.d/gzip.conf

RUN chmod 755 /usr/local/bin/rafiki-nginx-entrypoint.sh \
    && rm -f /etc/nginx/conf.d/default.conf

EXPOSE 80 443

HEALTHCHECK --interval=30s --timeout=5s --start-period=10s --retries=3 \
    CMD wget -qO- http://127.0.0.1/health >/dev/null || exit 1

ENTRYPOINT ["/usr/local/bin/rafiki-nginx-entrypoint.sh"]
