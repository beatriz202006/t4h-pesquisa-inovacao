-- Custo dos índices: espaço em disco e custo de escrita.
-- Uso: diagnosticos/coletar.sh diagnosticos/custo-indices.sql diagnosticos/custo-indices.txt
-- A parte de escrita copia linhas para tabelas auxiliares zz_* (apagadas no fim) e não altera os dados da aplicação.
-- Sao tabelas comuns (com WAL, usando shared_buffers), para o custo ficar proximo do de uma escrita real.

\echo '===== Tamanho de tabelas e indices ====='
SELECT c.relname AS objeto,
       CASE c.relkind WHEN 'r' THEN 'tabela' WHEN 'i' THEN 'indice' WHEN 'm' THEN 'visao materializada' END AS tipo,
       pg_size_pretty(pg_relation_size(c.oid)) AS tamanho
FROM pg_class c
JOIN pg_namespace n ON n.oid = c.relnamespace
WHERE n.nspname = 'public' AND c.relkind IN ('r', 'i', 'm')
ORDER BY pg_relation_size(c.oid) DESC;

\echo
\echo '===== Custo de escrita: inserir 200.000 pedidos ====='
\echo '(tempo da linha "Time" logo abaixo de cada INSERT; menor = mais barato)'
\timing on

CREATE TABLE zz_ped_sem (LIKE pedidos);
ALTER TABLE zz_ped_sem ADD PRIMARY KEY (id);
\echo 'Sem indices secundarios:'
INSERT INTO zz_ped_sem SELECT * FROM pedidos WHERE id <= 200000;

CREATE TABLE zz_ped_com (LIKE pedidos);
ALTER TABLE zz_ped_com ADD PRIMARY KEY (id);
CREATE INDEX ON zz_ped_com (cliente_id, criado_em DESC, id DESC);
CREATE INDEX ON zz_ped_com (status, criado_em DESC, id DESC) INCLUDE (cliente_id);
CREATE INDEX ON zz_ped_com (criado_em);
\echo 'Com os 3 indices secundarios de pedidos (cliente, status, criado_em):'
INSERT INTO zz_ped_com SELECT * FROM pedidos WHERE id <= 200000;

\echo
\echo '===== Custo de escrita: inserir 600.000 itens de pedido ====='
CREATE TABLE zz_it_sem (LIKE itens_pedido);
ALTER TABLE zz_it_sem ADD PRIMARY KEY (id);
\echo 'Sem indice secundario:'
INSERT INTO zz_it_sem SELECT * FROM itens_pedido WHERE pedido_id <= 200000;

CREATE TABLE zz_it_com (LIKE itens_pedido);
ALTER TABLE zz_it_com ADD PRIMARY KEY (id);
CREATE INDEX ON zz_it_com (pedido_id, id);
\echo 'Com o indice (pedido_id, id):'
INSERT INTO zz_it_com SELECT * FROM itens_pedido WHERE pedido_id <= 200000;
\timing off
DROP TABLE zz_ped_sem, zz_ped_com, zz_it_sem, zz_it_com;
