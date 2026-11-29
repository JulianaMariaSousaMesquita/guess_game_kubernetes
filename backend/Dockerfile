# syntax=docker/dockerfile:1
# ---------------------------------------------------------------------------
# Backend Flask do jogo de adivinhação.
# A versão do Python é um ARG: para atualizar basta mudar PYTHON_VERSION
# (no .env ou no docker-compose.yml) e reconstruir a imagem.
# ---------------------------------------------------------------------------
ARG PYTHON_VERSION=3.12
FROM python:${PYTHON_VERSION}-slim

# Evita .pyc dentro da imagem e garante logs sem buffer (aparecem em tempo real no docker logs)
ENV PYTHONDONTWRITEBYTECODE=1 \
    PYTHONUNBUFFERED=1

WORKDIR /app

# 1) Dependências primeiro: esta camada só é refeita se o requirements.txt mudar (cache de build)
COPY requirements.txt .
RUN pip install --no-cache-dir -r requirements.txt \
    && pip install --no-cache-dir "gunicorn==23.0.0"

# 2) Código da aplicação (somente o que o backend precisa; o código-fonte NÃO é alterado)
COPY guess/ ./guess/
COPY repository/ ./repository/
COPY run.py .

# Boa prática de segurança: não executar como root
RUN useradd --system --no-create-home appuser
USER appuser

EXPOSE 5000

# Verifica a rota /health que já existe na aplicação (a imagem slim não tem curl, então usamos o próprio Python)
HEALTHCHECK --interval=10s --timeout=3s --start-period=10s --retries=3 \
    CMD python -c "import urllib.request; urllib.request.urlopen('http://127.0.0.1:5000/health', timeout=2)" || exit 1

# Gunicorn é o servidor de produção (o "flask run" é só para desenvolvimento).
# "guess:create_app()" usa a factory que já existe em guess/__init__.py.
CMD ["gunicorn", "--bind", "0.0.0.0:5000", "--workers", "2", "--access-logfile", "-", "guess:create_app()"]
