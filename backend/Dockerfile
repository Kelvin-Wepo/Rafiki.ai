# Production backend image for Rafiki AI.
# Build from the repository root:
#   docker build -f backend/Dockerfile .

FROM python:3.12-slim

ENV PYTHONDONTWRITEBYTECODE=1 \
    PYTHONUNBUFFERED=1 \
    PYTHONPATH=/app/backend \
    PORT=8000 \
    WEB_CONCURRENCY=1

WORKDIR /app

RUN apt-get update && apt-get install -y --no-install-recommends \
        ffmpeg \
        libsm6 \
        libxext6 \
        curl \
        gosu \
    && rm -rf /var/lib/apt/lists/* \
    && groupadd --system --gid 10001 rafiki \
    && useradd --system --uid 10001 --gid rafiki --home-dir /app --shell /usr/sbin/nologin rafiki

COPY backend/requirements-prod.txt /tmp/requirements-prod.txt
RUN pip install --no-cache-dir -r /tmp/requirements-prod.txt \
    && rm /tmp/requirements-prod.txt

COPY backend/ /app/backend/
COPY backend/docker-entrypoint.sh /usr/local/bin/rafiki-backend-entrypoint.sh

RUN mkdir -p /app/backend/assets/avatars /app/backend/assets/avatar_cache /app/backend/data /app/backend/logs \
    && cp -a /app/backend/data /opt/rafiki-data-seed \
    && chmod 755 /usr/local/bin/rafiki-backend-entrypoint.sh \
    && chown -R rafiki:rafiki /app /opt/rafiki-data-seed

WORKDIR /app/backend

EXPOSE 8000

HEALTHCHECK --interval=30s --timeout=10s --start-period=50s --retries=3 \
    CMD curl -fsS "http://127.0.0.1:${PORT}/health" || exit 1

ENTRYPOINT ["/usr/local/bin/rafiki-backend-entrypoint.sh"]
# One worker by default: sessions and rate limits are in-process unless REDIS_URL is set.
CMD ["sh", "-c", "exec gunicorn main:app --worker-class uvicorn.workers.UvicornWorker --bind 0.0.0.0:${PORT} --workers ${WEB_CONCURRENCY} --timeout 120 --graceful-timeout 30 --keep-alive 5 --access-logfile - --error-logfile -"]
