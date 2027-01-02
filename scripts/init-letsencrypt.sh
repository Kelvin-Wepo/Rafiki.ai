#!/usr/bin/env bash
# Issue the first Let's Encrypt certificate for PUBLIC_DOMAIN and www.PUBLIC_DOMAIN.
# Run this only after DNS for both names points at this server.
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "${ROOT_DIR}"

if [ -f .env ]; then
  set -a
  # shellcheck disable=SC1091
  . ./.env
  set +a
fi

PUBLIC_DOMAIN="${PUBLIC_DOMAIN:-rafikiai.co.ke}"
CERTBOT_EMAIL="${CERTBOT_EMAIL:-}"

if [ -z "${CERTBOT_EMAIL}" ] || [ "${CERTBOT_EMAIL}" = "you@example.com" ]; then
  echo "Set CERTBOT_EMAIL in .env to a real address before requesting a certificate." >&2
  exit 1
fi

echo "Checking that ${PUBLIC_DOMAIN} resolves..."
getent hosts "${PUBLIC_DOMAIN}" || true

docker compose up -d nginx

docker compose run --rm --entrypoint certbot certbot certonly \
  --webroot -w /var/www/certbot \
  --email "${CERTBOT_EMAIL}" \
  --agree-tos \
  --no-eff-email \
  -d "${PUBLIC_DOMAIN}" \
  -d "www.${PUBLIC_DOMAIN}"

docker compose exec nginx nginx -s reload || docker compose restart nginx

echo
echo "Certificate request finished."
echo "Check HTTPS:"
echo "  curl -I https://${PUBLIC_DOMAIN}/health"
echo "Check renewal later with:"
echo "  docker compose run --rm --entrypoint certbot certbot renew --dry-run --webroot -w /var/www/certbot"
