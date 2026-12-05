# Prometheus Lab — Dashboards + Alertas no Telegram

## 1. Análise do projeto

| Serviço | Imagem / build | Porta | Função |
|---|---|---|---|
| `app` (monitor-api) | build `./app` (node:22-alpine, Express 5 + prom-client) | 3000 | API de estudo que expõe `/metrics` |
| `prometheus` | prom/prometheus:v3.5.0 | 9090 | Faz *scrape* de `app:3000` e dele mesmo a cada 5 s (retenção 7 d) |
| `grafana` | grafana/grafana:11.6.2 | 3001 | Visualização e alertas (admin/admin) |

Observações da análise:
- **Prometheus coleta métricas, não logs.** A API só escreve uma linha de log (`monitor-api running on port 3000`); requisições não são logadas. O "log" observável está nas métricas (`http_requests_total` etc.). Para logs de verdade seria preciso Loki + Promtail.
- O README diz que existe o dashboard "Monitor API - Prometheus Lab" provisionado, mas o repositório só traz o *datasource*. Os dashboards desta entrega preenchem essa lacuna.
- Métricas da API: `http_requests_total`, `http_request_duration_seconds` (histograma), `http_requests_errors_total`, `app_active_requests` + métricas padrão do Node (`process_*`, `nodejs_*`).
- Rotas: `/`, `/health`, `/api/produtos`, `/api/usuarios`, `/api/processamento` (200 ms–2 s), `/api/erro` (500), `/api/not-found-demo` (404). Rotas desconhecidas são agrupadas em `unmatched`.
- Cuidado com idle: sem tráfego, `rate()` fica vazio e divisões dão `NaN`. Por isso os painéis usam `clamp_min` / `or vector(0)` e os alertas tratam "sem dados".

## 2. Subir o ambiente

```bash
cp .env.example .env        # preencha depois com token e chat id
docker compose up -d --build
docker compose ps
docker compose logs app
```
Acessos: API http://localhost:3000 · Prometheus http://localhost:9090/targets · Grafana http://localhost:3001

Gerar tráfego (use `bash`, não precisa de chmod):
```bash
bash scripts/gerar-trafego.sh normal 60   # tráfego misto
bash scripts/gerar-trafego.sh erros 60    # dispara alerta de 5xx
bash scripts/gerar-trafego.sh lento 90    # dispara alerta de latência P95
```

## 3. Dashboards (pasta "Prometheus Lab" no Grafana, provisionados)

1. **Visão Geral do Tráfego** — API no ar, total, req/s, em andamento, uptime, req/s por rota, pizza por rota, tabela rota/método/status.
2. **Erros HTTP** — 5xx/4xx totais, % de 5xx, erros por status e por rota, erros acumulados.
3. **Latência e Desempenho** — P50/P95/P99, média, percentis no tempo, P95 por rota, buckets do histograma.
4. **Node.js Recursos e Runtime** — RSS/heap, CPU, event loop lag, GC, FDs, versão do Node.

## 4. Alertas

Regras (grupo `api-alertas`, avaliação a cada 10 s) em `grafana/provisioning/alerting/rules.yml`:

| Regra | Condição | For | Severidade |
|---|---|---|---|
| Erros 5xx acima do limite | `increase(5xx[1m]) > 3` | 30 s | critical |
| Latência P95 alta | P95 (2 m) `> 1,5 s` | 1 m | warning |
| API fora do ar | `up{job="monitor-api"} < 1` | 30 s | critical |

A *notification policy* envia ao contact point **Telegram Monitor** apenas `severity = critical|warning`.

### Configurar o Telegram (conforme o guia)
1. No Telegram, fale com **@BotFather** → `/newbot` → copie o **token**.
2. Abra seu bot, envie `/start` e uma mensagem.
3. Abra `https://api.telegram.org/bot<TOKEN>/getUpdates` e copie `chat.id`.
4. Coloque ambos no `.env`:
   ```
   TELEGRAM_BOT_TOKEN=...
   TELEGRAM_CHAT_ID=...
   ```
5. `docker compose up -d --force-recreate grafana`
6. Grafana → **Alerting → Contact points → Telegram Monitor → Test** (a mensagem deve chegar).
7. Rode `bash scripts/gerar-trafego.sh erros 90` e acompanhe em **Alerting → Alert rules**: Normal → Pending → Firing → mensagem no Telegram; ao parar o tráfego chega a mensagem de resolução.

> No `contact-points.yml`, o Chat ID fica literal e entre aspas porque o Grafana exige texto no campo `chatid`; o token continua apenas no `.env`.

Alternativa manual (sem provisionamento): crie o contact point pela UI com os campos Name / Integration=Telegram / BOT API Token / Chat ID e associe à regra ou à policy.

> **Segurança:** o token fica só no `.env` (já no `.gitignore`). Não o coloque em prints nem no repositório; se vazar, revogue no BotFather.

## 4.1 Evidências sugeridas para a entrega
- `docker compose ps` com os 3 serviços *healthy/up*
- Prometheus → Status → Targets (2 alvos UP)
- Print de cada um dos 4 dashboards com dados
- Contact point com teste enviado (token **oculto**) e a mensagem no Telegram
- Regra em estado Firing e o alerta recebido no Telegram

## 5. O que foi validado
Rodei a API Node (v22) e o Prometheus 3.5.0 localmente, gerei tráfego misto e executei **todas as expressões** dos 4 dashboards e das 3 regras contra o Prometheus: 0 erros, todas retornam dados. Com o tráfego de teste: 5xx = 30 (limite 3) e P95 ≈ 1,81 s (limite 1,5 s), ou seja, os dois alertas disparariam. Latência de /api/processamento ≈ média 1,2 s; demais rotas ≈ 1 ms.
