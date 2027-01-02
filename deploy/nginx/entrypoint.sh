#!/bin/sh
set -eu

PUBLIC_DOMAIN="${PUBLIC_DOMAIN:-rafikiai.co.ke}"
CERT_FILE="/etc/letsencrypt/live/${PUBLIC_DOMAIN}/fullchain.pem"
KEY_FILE="/etc/letsencrypt/live/${PUBLIC_DOMAIN}/privkey.pem"

mkdir -p /etc/nginx/conf.d /var/www/certbot

# Only PUBLIC_DOMAIN is substituted. Nginx variables such as $host stay intact.
envsubst '${PUBLIC_DOMAIN}' < /etc/nginx/templates/ip-http.conf > /etc/nginx/conf.d/00-ip.conf

if [ -f "$CERT_FILE" ] && [ -f "$KEY_FILE" ]; then
  envsubst '${PUBLIC_DOMAIN}' < /etc/nginx/templates/http-redirect.conf.template > /etc/nginx/conf.d/10-http.conf
  envsubst '${PUBLIC_DOMAIN}' < /etc/nginx/templates/https.conf.template > /etc/nginx/conf.d/20-https.conf
  echo "Nginx: HTTPS enabled for ${PUBLIC_DOMAIN}"
else
  envsubst '${PUBLIC_DOMAIN}' < /etc/nginx/templates/http-app.conf.template > /etc/nginx/conf.d/10-http.conf
  rm -f /etc/nginx/conf.d/20-https.conf
  echo "Nginx: HTTP only for ${PUBLIC_DOMAIN} (no Let's Encrypt certificate yet)"
fi

# Reload when Certbot replaces the certificate files.
(
  last=""
  while :; do
    sleep 3600
    if [ -f "$CERT_FILE" ]; then
      now=$(stat -c %Y "$CERT_FILE" 2>/dev/null || echo "")
      if [ -n "$now" ] && [ "$now" != "$last" ]; then
        if [ -n "$last" ]; then
          nginx -s reload || true
        fi
        last="$now"
      fi
    fi
  done
) &

exec nginx -g 'daemon off;'
