# Guess Game no Kubernetes (k3d) - Unidade 2

Jogo de adivinhação (React + Flask + PostgreSQL) executado em um cluster k3d.

## Arquitetura

```
Navegador -> localhost:8080 -> Service NodePort (30080) -> nginx (frontend)
                                                             |- /      -> React
                                                             |- /api/  -> Service backend:5000 -> Flask -> Service postgres:5432
```

## Componentes instalados

| Arquivo | Recurso | Função |
|---|---|---|
| `manifests/01-postgres.yaml` | Secret | Usuário e senha do banco |
| | ConfigMap | Script que cria a tabela `game` |
| | Service headless | Nome interno do banco |
| | StatefulSet + PVC | PostgreSQL 16 com dados persistentes (1Gi) |
| `manifests/02-backend.yaml` | Deployment | API Flask, com initContainer que espera o banco e probes em `/health` |
| | Service ClusterIP | Balanceia as requisições entre os pods da API |
| `manifests/03-frontend.yaml` | ConfigMap | Configuração do nginx (proxy reverso de `/api/`) |
| | Deployment | 2 réplicas do nginx com o React |
| | Service NodePort | Expõe a aplicação na porta 30080 |
| `manifests/04-hpa.yaml` | HorizontalPodAutoscaler | Escala o backend de 2 a 5 pods, com meta de 50% de CPU |
| `tests/load-generator.yaml` | Deployment | Gera carga para testar o HPA (não faz parte da aplicação) |

O metrics-server, usado pelo HPA, já vem instalado no k3s.

## Imagens

- `julianamesquita1995/guess-game-backend:1.0.0`
- `julianamesquita1995/guess-game-frontend:1.0.0`
- `postgres:16` e `busybox:1.36` (imagens oficiais)

## Pré-requisitos

Docker em execução, k3d, kubectl e git.

## Como executar

```bash
git clone https://github.com/JulianaMariaSousaMesquita/guess_game_kubernetes.git
cd guess_game_kubernetes
k3d cluster create guess-game --agents 1 -p "8080:30080@loadbalancer" --wait
kubectl apply -f k8s/manifests
kubectl rollout status statefulset/guess-game-postgres --timeout=300s
kubectl rollout status deployment/guess-game-backend --timeout=300s
kubectl rollout status deployment/guess-game-frontend --timeout=300s
```

Acesse **http://localhost:8080**. Sem navegador (por exemplo, na VM do curso), teste com:

```bash
curl http://localhost:8080/api/health
```

A resposta esperada é `{"status":"ok"}`.

Se a porta 8080 estiver ocupada, crie o cluster com outra (ex.: `-p "8081:30080@loadbalancer"`) e acesse por ela.

## Como jogar

1. Em **Maker**, digite uma senha e crie o jogo.
2. Copie o ID gerado.
3. Em **Breaker**, informe o ID e tente adivinhar a senha.

## Testar o autoscale

```bash
kubectl apply -f k8s/tests/load-generator.yaml
kubectl get hpa -w
```

Em 1 a 3 minutos a CPU passa de 50% e o número de réplicas sobe. No teste realizado, a CPU chegou a 227% e o backend foi de 2 para 5 pods.

Para encerrar (Ctrl+C para sair do `-w`):

```bash
kubectl delete -f k8s/tests/load-generator.yaml
```

Após alguns minutos o backend volta para 2 pods.

## Remover tudo

```bash
k3d cluster delete guess-game
```

## Limitações e melhorias futuras

- A senha do banco está no manifesto apenas para fins didáticos. Em produção, usar um gerenciador de segredos.
- O backend não reconecta se o pod do PostgreSQL reiniciar. Solução: `kubectl rollout restart deployment/guess-game-backend`.
