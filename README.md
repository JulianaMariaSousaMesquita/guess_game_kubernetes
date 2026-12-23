> **Unidade 2 (Kubernetes):** as instruções estão em [k8s/README.md](k8s/README.md).

# Jogo de Adivinhação — Flask + Postgres + NGINX com Docker Compose

Estrutura em containers para o jogo de adivinhação
[fams/guess_game](https://github.com/fams/guess_game): backend Python (Flask), banco Postgres e NGINX
servindo o frontend React e atuando como proxy reverso com balanceamento de carga.

> **O código-fonte da aplicação não foi alterado.** Tudo que foi adicionado é infraestrutura
> (Dockerfiles, Compose, NGINX, SQL de inicialização e documentação).
> O README original do jogo foi preservado em [`README.original.md`](README.original.md).

## 🌐 URL de acesso

Depois de subir os containers, abra no navegador:

**http://localhost:8080**

(Se a porta 8080 estiver ocupada, use outra: `APP_PORT=9090 docker compose up -d --build` e acesse `http://localhost:9090`.)

---

## Sumário

1. [Arquitetura](#arquitetura)
2. [Estrutura do repositório](#estrutura-do-repositório)
3. [Como instalar e rodar](#como-instalar-e-rodar)
4. [Como usar o jogo](#como-usar-o-jogo)
5. [Decisões de design](#decisões-de-design)
6. [Como atualizar cada componente](#como-atualizar-cada-componente)
7. [Testes de resiliência (para conferir)](#testes-de-resiliência-para-conferir)
8. [Variáveis de configuração](#variáveis-de-configuração)
9. [Limitações conhecidas](#limitações-conhecidas)

---

## Arquitetura

```
                       porta 8080 (única exposta ao host)
                                   │
                         ┌─────────▼──────────┐
   Navegador ──────────► │  frontend (NGINX)  │   serve o React compilado em  /
                         │  proxy reverso     │   encaminha  /api/*  → backend
                         └─────────┬──────────┘
                                   │  rede  app_net
              ┌────────────────────┼────────────────────┐
              ▼                    ▼                    ▼
      ┌──────────────┐     ┌──────────────┐     ┌──────────────┐
      │  backend #1  │     │  backend #2  │     │  backend #3  │   Flask + Gunicorn
      └──────┬───────┘     └──────┬───────┘     └──────┬───────┘   (réplicas idênticas)
             └────────────────────┼────────────────────┘
                                  │  rede  db_net  (internal)
                         ┌────────▼─────────┐
                         │   db (Postgres)  │──► volume  postgres_data
                         └──────────────────┘
```

Fluxo de uma jogada: o navegador chama `http://localhost:8080/api/create` → o NGINX remove o prefixo
`/api` e escolhe uma das réplicas do backend → o backend grava/lê no Postgres → a resposta volta pelo mesmo caminho.

## Estrutura do repositório

| Arquivo / pasta | Para que serve |
|---|---|
| `docker-compose.yml` | Define e orquestra os serviços, redes e volume |
| `backend/Dockerfile` | Imagem do backend Flask (Python 3.12 + Gunicorn) |
| `frontend/Dockerfile` | Imagem do NGINX com o React compilado (build em 2 etapas, Node 18) |
| `nginx/default.conf` | Configuração do NGINX: proxy reverso, balanceamento e fallback do React |
| `postgres/init.sql` | Cria a tabela `game` na primeira inicialização do banco |
| `.env.example` | Modelo das variáveis (versões, porta, senha). Copie para `.env` se quiser personalizar |
| `.dockerignore` | Mantém as imagens pequenas e sem arquivos locais |
| `README.original.md` | README original do jogo |

Código da aplicação (inalterado): `guess/`, `repository/`, `run.py`, `frontend/src/`, `frontend/public/`.

---

## Como instalar e rodar

### Pré-requisitos

- [Docker](https://docs.docker.com/get-docker/) com Docker Compose (comando `docker compose`; `docker-compose` também funciona)
- Acesso à internet na primeira execução (para baixar as imagens base e as dependências)

### Passo a passo

```bash
# 1. Clonar o repositório
git clone https://github.com/JulianaMariaSousaMesquita/guess_game.git
cd guess_game

# 2. (Opcional) personalizar versões, porta e senha
cp .env.example .env

# 3. Construir as imagens e subir tudo em segundo plano
docker compose up -d --build

# 4. Conferir o estado (todos devem ficar "running" e "healthy")
docker compose ps

# 5. Abrir no navegador
#    http://localhost:8080
```

A primeira subida demora alguns minutos (build do React e instalação das dependências). As seguintes são rápidas por causa do cache.

O `.env` é **opcional**: sem ele, o Compose usa os mesmos valores padrão do `.env.example`.

### Comandos úteis

```bash
docker compose logs -f              # logs de todos os serviços
docker compose logs -f backend      # logs apenas do backend
docker compose ps                   # estado e saúde dos containers
docker compose stop                 # para os containers (mantém os dados)
docker compose down                 # remove containers e redes (MANTÉM o volume com os dados)
docker compose down -v              # remove tudo, INCLUSIVE o volume (apaga o banco!)
```

## Como usar o jogo

1. Acesse **http://localhost:8080** e clique em **Maker**.
2. Digite uma frase secreta e envie. Anote o **game id** exibido.
3. Clique em **Breaker**, informe o game id e tente adivinhar a frase. O jogo responde quantas letras estão na posição correta e quantas estão em posição errada.

---

## Decisões de design

### Serviços

- **`db` — Postgres:** imagem oficial, sem build próprio. A aplicação já suporta Postgres nativamente
  (`FLASK_DB_TYPE=postgres`), então só informamos host, usuário, senha e nome do banco por variáveis de ambiente.
- **`backend` — Flask:** imagem própria. Usamos **Gunicorn** em vez do `flask run`, porque o servidor embutido do Flask é só para
  desenvolvimento. O Gunicorn chama a *factory* que já existe (`guess:create_app()`), sem alterar o código. Roda como usuário
  não-root e tem *healthcheck* usando a rota `/health` que a própria aplicação já oferece.
- **`frontend` — NGINX:** *build* em duas etapas: a primeira compila o React com Node 18; a segunda copia apenas os arquivos estáticos para uma
  imagem NGINX enxuta (sem Node e sem `node_modules`). O mesmo NGINX é o ponto de entrada e faz o proxy reverso.

### Como o frontend encontra o backend (sem mudar o código)

O React lê a URL do backend da variável `REACT_APP_BACKEND_URL`, fixada **no momento do build**.
Definimos `REACT_APP_BACKEND_URL=/api` (caminho relativo). Resultado:

- o navegador sempre fala só com o NGINX (mesmo host e porta), então **não há problema de CORS** e a URL funciona em qualquer máquina;
- o NGINX recebe `/api/create` e encaminha como `/create` para o backend (o prefixo `/api` evita conflito com as rotas do React, `/maker` e `/breaker`).

### Redes

Duas redes separam as responsabilidades (menor superfície de ataque):

- `app_net`: NGINX ↔ backend.
- `db_net` (`internal: true`): backend ↔ Postgres. Não tem saída para a internet e o NGINX **não enxerga** o banco.

Só o NGINX publica porta no host. Backend e banco não ficam acessíveis de fora.

### Volume e persistência

O Postgres grava em um **volume nomeado** (`postgres_data`), separado do ciclo de vida do container. Os dados sobrevivem a
`restart`, `docker compose down`, recriação e troca de versão da imagem. Só `docker compose down -v` apaga o volume.

O arquivo `postgres/init.sql` cria a tabela `game` na primeira inicialização do volume. Isso evita uma condição de corrida: sem ele, as 3 réplicas
executariam `CREATE TABLE IF NOT EXISTS` ao mesmo tempo no primeiro boot.

### Balanceamento de carga

O backend roda com **3 réplicas** (`deploy.replicas`, ajustável por `BACKEND_REPLICAS`). O NGINX balanceia assim:

- O Docker mantém um nome DNS (`backend`) que aponta para o IP de **todas** as réplicas.
- O NGINX usa o resolver do Docker (`127.0.0.11`) com `valid=5s` e `proxy_pass` com variável, então **re-resolve o nome a cada poucos segundos**
  e distribui as requisições entre todos os IPs encontrados.
- **Por que não um bloco `upstream` fixo?** Um `upstream` resolve o nome uma única vez, na partida do NGINX. Se uma réplica fosse recriada com outro IP
  (por exemplo, após uma atualização), o NGINX continuaria mandando tráfego para um endereço morto até ser reiniciado.
  Com a re-resolução, réplicas novas entram no balanceamento sozinhas e réplicas removidas saem.
- **Failover:** `proxy_next_upstream` faz o NGINX tentar outra réplica se a escolhida falhar (erro de conexão, timeout, 502/503/504), então o usuário não percebe uma réplica caída.

Observação: a distribuição vem do DNS round-robin do Docker, portanto é equilibrada em volume, mas não é estritamente alternada de uma requisição para a outra (você pode conferir no teste 1 da seção de resiliência).

### Resiliência e manutenção

| Requisito | Como foi atendido |
|---|---|
| Reinício automático | `restart: unless-stopped` em todos os serviços |
| Ordem de inicialização | `depends_on` com `condition: service_healthy`: o backend só sobe depois que o Postgres está pronto, e o NGINX só depois que o backend está saudável |
| Detecção de problemas | `healthcheck` no Postgres (`pg_isready`), no backend (`/health`) e no NGINX |
| Falha de uma réplica | O NGINX redireciona para as réplicas vivas (`proxy_next_upstream`) enquanto o Docker reinicia a que caiu |
| Dados do banco | Volume nomeado e separado |
| Atualização fácil | Versões parametrizadas (veja abaixo) |

---

## Como atualizar cada componente

Todas as versões estão no arquivo `.env` (modelo em `.env.example`). Para atualizar, **edite a versão e reaplique**; não é preciso mexer em código nem em Dockerfile.

| Componente | Variável | Como aplicar |
|---|---|---|
| Postgres | `POSTGRES_VERSION` (ex.: `16` → `16.4`) | `docker compose up -d db` |
| Backend (Python) | `PYTHON_VERSION` (ex.: `3.12` → `3.12.7`) | `docker compose up -d --build backend` |
| Frontend (Node, de build) | `NODE_VERSION` | `docker compose up -d --build frontend` |
| NGINX | `NGINX_VERSION` | `docker compose up -d --build frontend` |
| Versão publicada das imagens próprias | `BACKEND_VERSION`, `FRONTEND_VERSION` | Muda a *tag* da imagem (ex.: `guess-game-backend:1.1.0`) para versionar entregas |

Exemplo, atualizando o Postgres:

```bash
# 1. Edite o .env:  POSTGRES_VERSION=16.4
# 2. Reaplique somente o banco (o volume é reaproveitado, os dados ficam)
docker compose up -d db
# 3. Reinicie o backend para ele abrir novas conexões (veja "Limitações conhecidas")
docker compose restart backend
```

Se você usar uma imagem já publicada em um registry (em vez de construir localmente), troque o bloco `build:` pela linha `image: usuario/guess-game-backend:2.0.0` no `docker-compose.yml`: o restante da estrutura continua igual.

**Atenção ao Postgres:** trocar a versão *menor* (16.3 → 16.4) é seguro com o mesmo volume. Trocar a versão *maior* (16 → 17) exige migrar os dados
(`pg_dump`/`pg_restore` ou `pg_upgrade`), porque o formato dos arquivos muda entre versões maiores. Isso é uma regra do próprio Postgres, não da estrutura.

Para aumentar ou reduzir o número de réplicas do backend: ajuste `BACKEND_REPLICAS` no `.env` e rode `docker compose up -d`.

---

## Testes de resiliência (para conferir)

```bash
# 1. Balanceamento: o log mostra requisições chegando em containers diferentes
for i in $(seq 1 12); do curl -s -o /dev/null http://localhost:8080/api/health; done
docker compose logs backend | grep "GET /health"

# 2. Falha de um backend: simule uma queda (o processo principal do container encerra)
#    ATENÇÃO: não use "docker kill" nem "docker stop" aqui. O Docker entende esses comandos como
#    parada MANUAL e não aplica a política de reinício (ela só vale quando o container cai sozinho).
#    Se você parou algum container manualmente, volte com:  docker compose up -d
docker ps --filter "name=backend" --format "{{.Names}}"
docker exec <nome-de-um-backend> python -c "import os, signal; os.kill(1, signal.SIGTERM)"
for i in $(seq 1 10); do curl -s -o /dev/null -w "%{http_code} " http://localhost:8080/api/health; done   # só 200
docker compose ps        # em instantes o Docker reinicia o container sozinho (restart policy)

# 3. Persistência: crie um jogo, destrua tudo (sem -v) e suba de novo
docker compose down
docker compose up -d
# o game id criado antes continua válido na tela Breaker

# 4. Reinício automático do NGINX
docker exec $(docker compose ps -q frontend) nginx -s quit
docker compose ps        # em instantes volta a ficar "running"
```

---

## Variáveis de configuração

| Variável | Padrão | Descrição |
|---|---|---|
| `APP_PORT` | `8080` | Porta do host onde o NGINX é publicado |
| `POSTGRES_VERSION` | `16` | Tag da imagem `postgres` |
| `PYTHON_VERSION` | `3.12` | Tag da imagem base do backend |
| `NODE_VERSION` | `18` | Tag da imagem Node usada no build do React |
| `NGINX_VERSION` | `1.27` | Tag da imagem `nginx` |
| `BACKEND_VERSION` / `FRONTEND_VERSION` | `1.0.0` | Tags das imagens construídas localmente |
| `BACKEND_REPLICAS` | `3` | Quantidade de réplicas do backend |
| `POSTGRES_USER` / `POSTGRES_PASSWORD` / `POSTGRES_DB` | `postgres` / `secretpass` / `postgres` | Credenciais do banco |

> A senha padrão (`secretpass`) é apenas para estudo/avaliação. Em qualquer ambiente real, defina uma senha própria no `.env`
> (que está no `.gitignore` e não vai para o GitHub).

---

## Limitações conhecidas

Como o trabalho pede para **não alterar o código da aplicação**, os pontos abaixo ficam documentados em vez de corrigidos:

1. **Reconexão com o banco:** `repository/postgres.py` abre uma única conexão na inicialização e nunca reconecta. Se o container do Postgres reiniciar,
   os backends passam a responder erro 500 até serem reiniciados. Solução operacional: `docker compose restart backend`.
   Melhoria sugerida para o código: reconectar automaticamente ou usar um *pool* de conexões.
2. **Jogo inexistente retorna 500:** com Postgres, `retrieve()` devolve `None` e a rota espera `KeyError` (que gera 404). Comportamento original da aplicação.
3. **Senha no log:** a aplicação faz `print(app.config)` ao iniciar, o que inclui `DB_PASSWORD` nos logs do backend. Comportamento original da aplicação.
