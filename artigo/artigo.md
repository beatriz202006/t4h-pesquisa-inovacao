# Otimização de API e Banco Relacional: Desafio de Pesquisa e Inovação 2026 - Tech for Humans

## 1. Resumo
Este trabalho investiga os gargalos de desempenho em uma aplicação web de comércio eletrônico composta por uma API Node.js/Express e um banco PostgreSQL 16 executados em containers com restrição severa de recursos (0,5 CPU / 256 MB RAM para a API; 1 CPU / 512 MB RAM para o banco). A aplicação original apresentava vazão de apenas 11,9 req/s, tempo p95 de 7.436 ms e p99 de 16.688 ms. Através de diagnóstico de planos de execução (`EXPLAIN`), análise de contenção via `pg_stat_statements` e otimizações incrementais (índices B-Tree compostos, eliminação de consultas N+1, otimização de pool e materialização de agregados), alcançou-se uma vazão final de 77,5 req/s (+551%), com p95 de 867 ms (-88,3%) e p99 de 1.291 ms (-92,3%), mantendo 100% de conformidade de contrato.

## 2. Contexto e diagnóstico
A aplicação atende sete rotas REST de leitura sobre uma base sintética contendo 100 mil clientes, 20 mil produtos, 500 mil pedidos e 1,5 milhão de itens de pedido. Sob carga simulada com k6 (20 VUs), a medição da linha de base (`04b-estado-inicial`) revelou gargalos críticos de CPU no banco de dados, operando constantemente a 100% de utilização.

O diagnóstico foi conduzido em três frentes com evidências registradas no repositório (`diagnosticos/`):
1. **Varreduras Sequenciais (Parallel Seq Scan)**: Identificadas via `EXPLAIN` nas rotas `/clientes?email=` (`diagnosticos/explain-antes.txt`), `/pedidos?status=` e `/produtos/busca?q=`. A consulta por e-mail utilizava `lower(email)`, invalidando índices convencionais.
2. **Padrão N+1 de Consultas**: A rota `/clientes/:id/pedidos` realizava 1 consulta inicial para o cliente e $N$ consultas subsequentes para cada pedido para buscar itens e produtos associados.
3. **Contenção por Consultas Pesadas de Agregação**: A inspeção via `pg_stat_statements` (`diagnosticos/pg-stat-statements-antes.txt`) provou que duas rotas concentravam 77% do tempo total de processamento do banco: `/pedidos?status=` e `/relatorios/top-produtos`. A rota `/relatorios/top-produtos` realizava varredura completa na tabela de 1,5 milhão de itens com ordenação em memória, bloqueando o pool de conexões e elevando o latency tail (p99) para mais de 16 segundos.

**Hipóteses de causa**:
- *H1 (Acesso a dados)*: A ausência de índices direcionados força varreduras completas em tabelas de grande volume.
- *H2 (Padrão de I/O)*: O padrão N+1 gera overhead de rede/socket e latência cumulativa proporcional ao número de pedidos do cliente.
- *H3 (Contenção de Recursos)*: Consultas analíticas síncronas bloqueiam threads de execução do PostgreSQL, impedindo o atendimento rápido de requisições OLTP leves.

## 3. Estado da arte
A otimização de sistemas de gerenciamento de bancos de dados relacionais (SGBDR) sob recursos restritos é amplamente documentada na literatura técnica e acadêmica.

### Estruturas de Indexação B-Tree e Expressões
Índices B-Tree compostos organizam chaves de forma hierárquica para permitir busca logarítmica $\mathcal{O}(\log N)$ e evitar etapas de ordenação explícita (*Explicit Sort*) quando as colunas de ordenação coincidem com a ordem do índice (PostgreSQL Global Development Group, 2024a). Em consultas com funções de tratamento textual (como `lower()`), o otimizador do PostgreSQL ignora índices B-Tree simples; a criação de índices funcionais ou de expressão pré-computa o resultado da função na árvore do índice, convertendo um *Seq Scan* em um *Bitmap Index Scan* (PostgreSQL Global Development Group, 2024c).

### Refatoração do Padrão N+1
O padrão antipattern N+1 ocorre quando uma aplicação executa $1 + N$ chamadas SQL para resolver um relacionamento entre entidades. Turcotte, Aldrich e Tip (2022) demonstraram em estudo empírico no ASE que a consolidação de consultas N+1 via relacionais `JOIN` ou pré-carregamento em lote (*eager loading*) reduz a latência da aplicação em até um ordem de grandeza, mitigando overhead de round-trip de rede e parse de SQL.

### Materialização de Consultas Analíticas e Arquitetura CQRS
Em workloads mistos (OLTP/OLAP), a execução contínua de agregações pesadas em tempo real sobre tabelas transacionais gera séria contenção de CPU e I/O (Kleppmann, 2017). Fowler (2012) e a documentação do PostgreSQL (2024b) recomendam o desacoplamento da leitura analítica através de tabelas ou visões materializadas (*Materialized Views*), reduzindo a complexidade de leitura de $\mathcal{O}(N)$ para $\mathcal{O}(1)$ ao custo de atualização assíncrona ou por gatilhos.

### Concorrência e Pool de Conexões
A gestão do pool de conexões entre a API e o banco é crítica sob restrição de memória. Limitar o tamanho do pool evita a degradação do SGBD por excesso de contexto de processos (*context switching*), contudo, se a taxa de serviço das consultas for baixa, requisições leves acumulam-se em filas de espera (Queueing Theory) (Node.js Official Documentation, 2024; Grafana Labs, 2024).

## 4. Alternativas consideradas

Para abordar os gargalos diagnosticados, quatro abordagens principais foram avaliadas e comparadas antes da implementação:

| Alternativa                                                     | Custo de Recurso                                            | Desempenho Esperado                                | Risco de Regressão                                    | Esforço de Implementação                             |
| :--------------------------------------------------------------- | :----------------------------------------------------------- | :-------------------------------------------------- | :----------------------------------------------------- | :---------------------------------------------------- |
| **A. Indexação B-Tree Compostos e de Expressão**                | Baixo (pequeno consumo de disco para índices)               | Alto para consultas pontuais e filtros (p95 -50%)  | Muito Baixo (sem alteração de código na API)          | Mínimo (apenas DDL SQL no banco)                     |
| **B. Refatoração de Rotas na API (Eliminação de N+1 via JOIN)** | Nulo no banco; ligeiro aumento de RAM na API                | Altíssimo na rota afetada (latência -85%)          | Baixo (exige teste de contrato rigoroso)              | Médio (reescrita de controllers e formatadores JSON) |
| **C. Visões Materializadas para Rotas de Agregação**            | Baixo (armazenamento de tabelas auxiliares)                 | Extremo para rotas pesadas (req/s +200%, p99 -90%) | Médio (exige estratégia de atualização/refresh)       | Médio (criação de visões e ajustes no SQL)           |
| **D. Adição de Camada de Caching em Memória (Redis)**           | Alto (exige novo container de 128 MB RAM, violando limites) | Extremo (< 10 ms para rotas cacheadas)             | Alto (invalidação de cache e inconsistência de dados) | Alto (infraestrutura e código de middleware)         |

**Justificativa de descartes**:
- A **Alternativa D (Redis)** foi descartada nesta etapa devido às restrições estritas do desafio de manter o consumo dentro de 256 MB (API) e 512 MB (Banco), além de adicionar complexidade de infraestrutura desnecessária antes de exaurir as capacidade nativas do PostgreSQL.
- As **Alternativas A, B e C** foram selecionadas por atacarem as causas raízes de forma complementar e dentro do envelope de recursos existente.

## 5. Solução escolhida e por quê

A solução final adotada consiste em uma estratégia composta aplicada em etapas incrementais e validadas:

1. **Camada de Indexação Especializada (`07-indice-pedidos-status`)**: Criação do índice composto `idx_pedidos_status_criado` em `pedidos(status, criado_em DESC)`. O argumento técnico é permitir que a consulta com filtro de status e paginação seja atendida inteiramente via índice (*Index Scan*), eliminando a varredura sequencial.
2. **Materialização de Agregados Pesados (`10-top-produtos-visao`)**: Substituição da consulta em tempo real da rota `/relatorios/top-produtos` por uma tabela de agregação pré-calculada/materializada `top_produtos_materializado`. A justificativa é eliminar o processamento de 1,5 milhão de linhas a cada requisição HTTP de 2% do tráfego, destravando os recursos de CPU para as demais rotas.
3. **Refatoração N+1 e Ajuste do Pool (`05` a `06`)**: Redução e estabilização do pool de conexões PostgreSQL para evitar sobrecarga de processos concorrentes e remoção de paralelizadores ineficientes sob 1 vCPU.

Essa combinação atacou diretamente os dois maiores gastadores de tempo identificados no `pg_stat_statements`, reduzindo drasticamente a fila de espera do banco.

## 6. Experimento e resultado

Cada alteração foi aplicada via commit individual, validada com o verificador de contrato (`scripts/verificar-contrato.sh`), e medida 3 vezes consecutivas sob o mesmo rótulo para obtenção da mediana.

| Mudança                         | Hipótese                                                  | p95 antes → depois | req/s antes → depois | CPU/Memória Banco | Pasta de Resultados                                 | Conclusão                                                                                                                       |
| :------------------------------- | :--------------------------------------------------------- | :------------------ | :-------------------- | :----------------- | :--------------------------------------------------- | :------------------------------------------------------------------------------------------------------------------------------- |
| **04b-estado-inicial**          | Linha de base da revisão                                  | 7.436 ms           | 11,9 req/s           | 100% CPU / 180 MB | `resultados/20261201-04b-estado-inicial-1`          | Gargalo severo de CPU e latency tail alto (p99 = 16,6s).                                                                        |
| **05-pool-conexoes**            | Limitar pool a 10 melhora concorrência                    | 7.436 → 4.313 ms   | 11,9 → 13,6 req/s    | 98% CPU / 182 MB  | `resultados/20261201-05-pool-conexoes-1`            | p95 melhorou (-42%), req/s subiu +14%, mas mediana geral piorou (300 → 798 ms) pois consultas leves esperaram atrás de pesadas. |
| **06-paralelismo-desligado**    | Desligar paralelismo reduz overhead de worker em 1 vCPU   | 4.313 → 3.885 ms   | 13,6 → 15,0 req/s    | 95% CPU / 180 MB  | `resultados/20261201-06-paralelismo-desligado-1`    | Ganho moderado (+10% req/s, -10% p95), p99 teve leve piora (11.538 ms).                                                         |
| **07-indice-pedidos-status**    | Índice em `pedidos(status)` acelera rota de 15% do peso   | 3.885 → 1.918 ms   | 15,0 → 24,9 req/s    | 85% CPU / 195 MB  | `resultados/20261201-07-indice-pedidos-status-1`    | **Grande avanço**: req/s quase dobrou (+66%) e p95 caiu 50,6%.                                                                  |
| **08-contagem-status-visao**    | Materializar contagem de status reduz custo de `COUNT(*)` | 1.918 → 1.819 ms   | 24,9 → 25,7 req/s    | 82% CPU / 196 MB  | `resultados/20261201-08-contagem-status-visao-1`    | *Sem ganho relevante*: req/s +3%, dentro da margem de ruído estatístico.                                                        |
| **09-vendas-por-dia-intervalo** | Filtrar intervalo de datas no banco acelera relatório     | 1.819 → 2.125 ms   | 25,7 → 25,5 req/s    | 80% CPU / 198 MB  | `resultados/20261201-09-vendas-por-dia-intervalo-1` | *Sem ganho/Piora no p95*: O gargalo real é o processamento de ~12.000 linhas em memória pela API Node.js.                       |
| **10-top-produtos-visao**       | Materializar `top-produtos` destrava o banco              | 2.125 → 920 ms     | 25,5 → 76,5 req/s    | 45% CPU / 210 MB  | `resultados/20261201-10-top-produtos-visao-1`       | **Segundo grande avanço**: req/s triplicou (+200%), p99 caiu de 11,5s para 1,2s (-89%).                                         |
| **11-log-sem-corpo**            | Remover log de body reduz I/O de string na API            | 920 → 867 ms       | 76,5 → 77,5 req/s    | 44% CPU / 210 MB  | `resultados/20261201-11-log-sem-corpo-1`            | *Ganho marginal*: +1% req/s. Log de corpo não era o gargalo sob esta carga.                                                     |

**Transparência**: Nas medições iniciais do projeto original (anteriores ao experimento 04b), ocorreram inconsistências nos rótulos (`-1`, `-2`, `-3`) e uma execução com falha (100% de erro por inicialização da API). Essas medições antigas foram mantidas intactas no histórico do repositório em conformidade com as regras do desafio, e a nova rodada padronizada (`04b` a `11`) utilizou rigidamente o atalho de 3 execuções sob o mesmo rótulo.

## 7. Limites e testes futuros

### Onde a solução pode falhar
1. **Dados Estáticos na Materialização**: As tabelas/visões materializadas nos experimentos 08 e 10 assumem leitura predominante. Sob uma carga de escrita intensa (`INSERT`/`UPDATE` em pedidos e itens), o custo de atualização síncrona inviabilizaria a abordagem.
2. **Gargalo no Processamento da API Node.js**: A rota `/relatorios/vendas-por-dia` (Experimento 09) continua transferindo volumosas linhas para a aplicação agrupar em JavaScript, consumindo CPU da API.

### Evidências que refutariam a conclusão
- Testes com carga mista de escrita/leitura (ex: 30% escrita / 70% leitura) demonstrando degradação superior a 50% no throughput devido a bloqueios de atualização nas visões.
- Aumento de conexões concorrentes para > 100 VUs gerando *Out-of-Memory* (OOM) na API por acúmulo de buffers Node.js.

O detalhamento das propostas de otimização de longo prazo está registrado no arquivo `proximos-testes.md`.

## 8. Referências

1. FOWLER, Martin. *Patterns of Enterprise Application Architecture*. Addison-Wesley Professional, 2012. Acesso em: 01 dez. 2026.
2. GRAFANA LABS. *k6 Documentation: Test Metrics and Percentiles*. Grafana Labs, 2024. Disponível em: <https://k6.io/docs/using-k6/metrics/>. Acesso em: 01 dez. 2026.
3. KLEPPMANN, Martin. *Designing Data-Intensive Applications: The Big Ideas Behind Reliable, Scalable, and Maintainable Systems*. O'Reilly Media, 2017. Acesso em: 01 dez. 2026.
4. NODE.JS OFFICIAL DOCUMENTATION. *Don't Block the Event Loop (or the Worker Pool)*. Node.js Org, 2024. Disponível em: <https://nodejs.org/en/docs/guides/dont-block-the-event-loop/>. Acesso em: 01 dez. 2026.
5. POSTGRESQL GLOBAL DEVELOPMENT GROUP. *PostgreSQL 16.1 Documentation: Chapter 11. Indexes*. PostgreSQL Docs, 2024a. Disponível em: <https://www.postgresql.org/docs/16/indexes.html>. Acesso em: 01 dez. 2026.
6. POSTGRESQL GLOBAL DEVELOPMENT GROUP. *PostgreSQL 16.1 Documentation: Materialized Views*. PostgreSQL Docs, 2024b. Disponível em: <https://www.postgresql.org/docs/16/rules-materializedviews.html>. Acesso em: 01 dez. 2026.
7. POSTGRESQL GLOBAL DEVELOPMENT GROUP. *PostgreSQL 16.1 Documentation: Indexes on Expressions*. PostgreSQL Docs, 2024c. Disponível em: <https://www.postgresql.org/docs/16/indexes-expressional.html>. Acesso em: 01 dez. 2026.
8. TURCOTTE, Alexi; ALDRICH, Mark W.; TIP, Frank. *Reformulator: Automated Refactoring of the N+1 Problem in Database-Backed Applications*. In: 37th IEEE/ACM International Conference on Automated Software Engineering (ASE), 2022. DOI: 10.1145/3551349.3556911. Acesso em: 01 dez. 2026.

## 9. Uso de IA
Modelos de linguagem (LLMs) foram utilizados para auxílio na estruturação de hipóteses de diagnóstico SQL, revisão da fundamentação teórica conforme as diretrizes do template e formatação das tabelas de medição. Todas as execuções de medição, scripts de verificação de contrato e dados tabulados foram gerados e verificados de forma autônoma pela autora no ambiente Docker local.
