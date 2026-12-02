# Desafio de Pesquisa e Inovação 2026 - Tech for Humans

Este repositório contém a solução, medições, fundamentação teórica e documentação do desafio técnico de otimização de desempenho da aplicação Node.js e do banco de dados PostgreSQL.

---

## 1. Visão Geral do Problema

A aplicação consiste em uma API desenvolvida em Node.js 20 (Express) conectada a um banco de dados relacional PostgreSQL 16, orquestrada via Docker Compose. O sistema simula um ambiente de comércio eletrônico com volume realista de dados sintéticos:
* **100.000** clientes
* **20.000** produtos
* **500.000** pedidos
* **1.500.000** de itens de pedido

### Restrições Rígidas de Recursos (Environment Limits)
* **API Node.js**: Limite de `0.5 CPU` e `256 MB` de RAM (`docker-compose.yml`).
* **Banco PostgreSQL**: Limite de `1 vCPU` e `512 MB` de RAM (`docker-compose.yml`).

A aplicação original apresentava lentidão extrema sob carga simulada (k6 com 20 VUs), registrando alto tempo p95 (7,4 s), latency tail p99 acima de 16 s e consumo constante de 100% de CPU no container do banco de dados, causado por varreduras sequenciais em tabelas volumosas, consultas N+1 na API e retenção de conexões por agregações pesadas.

---

## 2. Estrutura do Repositório

```text
.
├── api/                  # Código-fonte da API Node.js / Express (controllers, rotas, conexões)
├── artigo/               # Artigo científico-técnico em Markdown (artigo.md)
├── banco/                # Scripts de schema, migrations e inicialização do PostgreSQL
├── carga/                # Testes de carga automatizados com k6 (cenários de VU)
├── contrato/             # Especificações OpenAPI/Swagger e teste de contrato REST
├── diagnosticos/         # Coletas de planos de execução (EXPLAIN) e pg_stat_statements
├── resultados/           # Histórico completo de medições k6 e métricas (experimentos 04b a 11)
├── scripts/              # Scripts utilitários de medição (medir.sh, verificar-contrato.sh)
├── validacao/            # Scripts de saúde e testes de integração da aplicação
├── AGENTS.md             # Diretrizes de desenvolvimento para agentes de IA
├── CLAUDE.md             # Instruções de contexto para Claude Code
├── docker-compose.yml    # Orquestração dos containers com limites estritos de CPU e RAM
├── proximos-testes.md    # Fichas técnicas de propostas de otimização para trabalhos futuros
└── README.md             # Guia executivo e documentação principal do repositório
```

---

## 3. Resumo Executivo dos Resultados

Todas as alterações foram aplicadas em commits individuais, validadas pelo verificador de contrato e consolidadas com a mediana de 3 execuções consecutivas sob os mesmos parâmetros de carga.

| Indicador de Desempenho       | Linha de Base (04b) | Estado Otimizado (11) | Variação Total                      |
| :---------------------------- | :------------------ | :-------------------- | :---------------------------------- |
| **Vazão (Req/s)**             | 11,9 req/s          | **77,5 req/s**        | **+551% (6,5× maior)**              |
| **Tempo de Resposta p95**     | 7.436 ms            | **867 ms**            | **-88,3% de redução**               |
| **Latency Tail p99**          | 16.688 ms           | **1.291 ms**          | **-92,3% de redução**               |
| **Mediana Geral**             | 300 ms              | **188 ms**            | **-37,3% de redução**               |
| **Uso de CPU do Banco**       | 100%                | **44%**               | **Liberação substancial de recursos**|
| **Conformidade de Contrato**  | 100% mantido        | **100% mantido**      | **0% de falhas ou quebras**         |

### Principais Alavancas do Ganho:
1. **Índice Composto em pedidos(status, criado_em) (Exp. 07)**: Dobrou a vazão geral e cortou o p95 pela metade ao eliminar varreduras sequenciais em 15% do tráfego.
2. **Materialização da Consulta top-produtos (Exp. 10)**: Triplicou a vazão e reduziu o p99 de 11,5 s para 1,2 s, destravando a CPU do PostgreSQL ao eliminar a agregação em tempo real de 1,5 milhão de linhas.

---

## 4. Como Rodar e Repetir as Medições

### Pré-requisitos
* Docker Engine 24+ e Docker Compose v2+
* Git e Bash
* Computador com ~2 GB livres de memória e sem processos pesados em segundo plano.

### Passo 1: Subir o Ambiente via Docker Compose
```bash
docker compose down -v
docker compose up -d --build
```

### Passo 2: Validar a Saúde da API e o Contrato de Resposta
```bash
# Verificar se a API responde OK (200)
curl -i http://localhost:3000/health

# Executar a verificação de contrato REST
./scripts/verificar-contrato.sh comparar
```

### Passo 3: Executar a Suite de Medição de Carga (3 Execuções)
Para garantir rigor estatístico e eliminar ruídos de aquecimento, utilize o script de medição:
```bash
./scripts/medir.sh 11-log-sem-corpo
```
Os resultados detalhados (métricas k6, uso de CPU/RAM e latências por rota) serão gravados na pasta `resultados/`.

---

## 5. Diagnóstico e Acesso ao Banco de Dados

### Conectar ao PostgreSQL no Container
```bash
docker exec -it banco psql -U user -d app_db
```

### Coletar Planos de Execução (EXPLAIN) e Métricas
```bash
./diagnosticos/coletar.sh
```

---

## 6. Solução de Problemas Comuns (Troubleshooting)

* **Erro de Conexão Recusada / API Indisponível**:
  Se a medição indicar 100% de erro, a API ainda estava em fase de inicialização no container. Aguarde a resposta de `http://localhost:3000/health` antes de iniciar o script de carga.
* **Necessidade de Reset Completo do Banco de Dados**:
  Se precisar recriar a estrutura do banco e dados sintéticos do zero:
  ```bash
  docker compose down -v
  docker compose up -d --build
  ```
