# syntax=docker/dockerfile:1
# ---------------------------------------------------------------------------
# Frontend React + NGINX (servidor de arquivos estáticos E proxy reverso).
# Build em duas etapas (multi-stage): a imagem final contém só o NGINX e os
# arquivos estáticos já compilados, sem Node nem node_modules.
# O contexto de build é a RAIZ do repositório (veja docker-compose.yml).
# ---------------------------------------------------------------------------
ARG NODE_VERSION=18
ARG NGINX_VERSION=1.27

# ---------- Etapa 1: compilar o React ----------
FROM node:${NODE_VERSION}-alpine AS build

WORKDIR /app

# O Cypress (testes e2e) baixaria um binário grande que não é necessário para compilar o site
ENV CYPRESS_INSTALL_BINARY=0

# Dependências primeiro, para aproveitar o cache de camadas
COPY frontend/package.json frontend/package-lock.json ./
RUN npm ci

COPY frontend/ ./

# O React "assa" esta variável no JavaScript no momento do build.
# Usamos um caminho relativo (/api): o navegador chama o mesmo host/porta do NGINX,
# e o NGINX encaminha para o backend. Assim não há CORS nem URL fixa de backend.
ARG REACT_APP_BACKEND_URL=/api
ENV REACT_APP_BACKEND_URL=${REACT_APP_BACKEND_URL}

RUN npm run build

# ---------- Etapa 2: NGINX ----------
FROM nginx:${NGINX_VERSION}-alpine

# Substitui a configuração padrão pela nossa (proxy reverso + balanceamento + SPA)
COPY nginx/default.conf /etc/nginx/conf.d/default.conf
COPY --from=build /app/build /usr/share/nginx/html

EXPOSE 80

HEALTHCHECK --interval=10s --timeout=3s --start-period=5s --retries=3 \
    CMD wget -q -O /dev/null http://127.0.0.1/nginx-health || exit 1
