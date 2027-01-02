#!/bin/sh
set -eu

# Named volumes hide the image copy of backend/data. Restore seed documents on
# first boot, then keep JSON/Chroma files on the volume across rebuilds.
if [ ! -d /app/backend/data/documents ] && [ -d /opt/rafiki-data-seed ]; then
  mkdir -p /app/backend/data
  cp -a /opt/rafiki-data-seed/. /app/backend/data/
fi

mkdir -p /app/backend/data /app/backend/logs /app/backend/assets/avatars /app/backend/assets/avatar_cache

if [ "$(id -u)" = "0" ]; then
  chown -R rafiki:rafiki /app/backend/data /app/backend/logs /app/backend/assets
  exec gosu rafiki "$@"
fi

exec "$@"
