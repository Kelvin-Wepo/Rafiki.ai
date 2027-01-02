# Production frontend: build the Vite app, then serve the static files with Nginx.

FROM node:20-alpine AS build

WORKDIR /app

COPY package.json package-lock.json .npmrc ./
RUN npm ci

COPY . .

# Empty VITE_API_URL means the browser calls the same origin. The reverse proxy
# sends API paths to the backend, so the built files work on the server IP and
# on rafikiai.co.ke without a rebuild.
ARG VITE_API_URL=
ARG VITE_BACKEND_URL=
ENV VITE_API_URL=${VITE_API_URL} \
    VITE_BACKEND_URL=${VITE_BACKEND_URL}

RUN npm run build

FROM nginx:1.27-alpine

COPY nginx.conf /etc/nginx/conf.d/default.conf
COPY --from=build /app/dist /usr/share/nginx/html

EXPOSE 80

HEALTHCHECK --interval=30s --timeout=5s --start-period=10s --retries=3 \
    CMD wget -qO- http://127.0.0.1/ >/dev/null || exit 1
