# Fichas Técnicas de Ideias e Testes Futuros (proximos-testes.md)

Este documento compila as ideias e propostas técnicas investigadas durante a fase de pesquisa que não foram aplicadas ou testadas no ciclo atual de desenvolvimento devido a restrições de tempo, limites estritos de hardware (0,5 CPU / 256 MB RAM na API; 1 CPU / 512 MB RAM no Banco) ou necessidade de alterações de contrato externo.

---

## Ficha 1: Agregação Nativa em SQL para a Rota `/relatorios/vendas-por-dia`

* **Fonte / Referência**: Alshemaimri et al. (2021) — Antipadrão *Inefficient Computation (IC)*; PostgreSQL Docs (2024) — *Aggregate Functions and GROUP BY*.
* **Hipótese de Ganho**: No Experimento 09, a otimização de intervalo de datas no banco não gerou ganho de req/s porque a API Node.js continuou recebendo até 12.000 linhas e realizando o agrupamento e somatório em memória JavaScript. Transferir a agregação inteira para a consulta SQL (`SUM(itens.preco_unitario * itens.quantidade)`, `GROUP BY DATE(p.criado_em)`) reduz a transferência de rede em 99% e economiza uso de CPU/RAM da API Express.
* **Como Testar**:
  1. Reescrever a consulta no repositório da API para retornar diretamente as linhas consolidadas por dia via SQL.
  2. Medir o consumo de CPU e memória do container da API e do banco durante o teste de carga com k6.
* **O que Precisaria para Testar**:
  - Ajuste no controller da API em Node.js e validação estrita via `scripts/verificar-contrato.sh` para garantir que o formato do JSON de saída permaneça 100% idêntico ao original.

---

## Ficha 2: Implementação de Cache de Leitura em Memória com Redis para Rotas Analíticas

* **Fonte / Referência**: Redis Official Documentation — *In-Memory Caching Patterns* (2024); Kleppmann (2017) — *Caching and Data Systems*.
* **Hipótese de Ganho**: Redução drástica da latência para menos de 10 ms nas rotas de relatório (`/relatorios/vendas-por-dia` e `/relatorios/top-produtos`) e eliminação total de consultas recorrentes ao banco PostgreSQL para dados agregados, desonerando a CPU do banco em até 40%.
* **Como Testar**:
  1. Adicionar o serviço `redis:alpine` no `docker-compose.yml`.
  2. Implementar middleware na API Node.js para checar a chave de cache antes de consultar o banco.
  3. Definir TTL de 300 segundos para os resultados agregados.
  4. Medir a vazão e o p95 via `scripts/medir.sh`.
* **O que Precisaria para Testar**:
  - Alocação de uma fatia de recursos exclusiva para o container de cache (ex: 64 MB RAM) sem violar o orçamento global do desafio.
  - Instalação de biblioteca de cliente Redis (`ioredis`) na aplicação Express.

---

## Ficha 3: Paginação Baseada em Cursor (Keyset Pagination) na Rota `/pedidos`

* **Fonte / Referência**: Markus Winand — *Use The Index, Luke: Keyset Pagination Patterns* (2017).
* **Hipótese de Ganho**: A rota `/pedidos?status=&pagina=` atual utiliza `OFFSET` e `LIMIT`. Conforme a página avança, o PostgreSQL precisa ler e descartar milhares de linhas descartadas pelo `OFFSET`. A paginação por cursor usando `WHERE (criado_em, id) < (:ultimo_criado_em, :ultimo_id)` garante tempo de resposta de ordem $\mathcal{O}(1)$ independente da profundidade da página.
* **Como Testar**:
  1. Modificar a query da rota para aceitar o parâmetro `cursor`.
  2. Adicionar o índice composto `idx_pedidos_status_criado_id` em `pedidos(status, criado_em DESC, id DESC)`.
  3. Comparar a latência em chamadas com offsets elevados (ex: página 100 vs página 1).
* **O que Precisaria para Testar**:
  - Alteração no contrato da API (aceitar o campo `cursor` em substituição ou adição ao campo `pagina`), o que atualmente violaria a regra de não alterar o contrato externo da aplicação.

---

## Ficha 4: Arquitetura de Read Replicas com Streaming Replication do PostgreSQL

* **Fonte / Referência**: Moreira (2026) — *Connection Pooling e Réplicas*; PostgreSQL Global Development Group (2024).
* **Hipótese de Ganho**: Escalar horizontalmente a capacidade de leitura direcionando rotas analíticas para uma réplica somente-leitura (*Read Replica*), liberando a instância primária exclusivamente para escritas e leituras OLTP rápidas.
* **Como Testar**:
  1. Configurar um container secundário `banco-replica` no Docker Compose com replicação via WAL.
  2. Configurar a API com dois pools de conexão separados: um de escrita (master) e um de leitura (replica).
  3. Executar o script de carga com 50 VUs simultâneas.
* **O que Precisaria para Testar**:
  - Ambiente de desenvolvimento configurável com limites de CPU e memória ajustáveis, permitindo rodar duas instâncias de PostgreSQL sem sobrecarregar a máquina host
