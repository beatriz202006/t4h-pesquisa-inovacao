-- Consultas de cada rota como estavam no commit 5094c85 (apos os experimentos 01 a 04)
-- Cada consulta roda duas vezes: a 1a com o cache possivelmente frio, a 2a com o cache quente.
-- Uso: diagnosticos/coletar.sh diagnosticos/consultas-antes.sql diagnosticos/<saida>.txt
\pset footer off
SHOW max_parallel_workers_per_gather;
SHOW shared_buffers;
SHOW work_mem;

\echo
\echo '===== GET /clientes/:id - 1a execucao ====='
EXPLAIN (ANALYZE, BUFFERS)
SELECT * FROM clientes WHERE id = 54321;

\echo
\echo '===== GET /clientes/:id - 2a execucao ====='
EXPLAIN (ANALYZE, BUFFERS)
SELECT * FROM clientes WHERE id = 54321;

\echo
\echo '===== GET /clientes?email= - 1a execucao ====='
EXPLAIN (ANALYZE, BUFFERS)
SELECT * FROM clientes WHERE lower(email) = lower('cliente54321@exemplo.com') ORDER BY id;

\echo
\echo '===== GET /clientes?email= - 2a execucao ====='
EXPLAIN (ANALYZE, BUFFERS)
SELECT * FROM clientes WHERE lower(email) = lower('cliente54321@exemplo.com') ORDER BY id;

\echo
\echo '===== GET /clientes/:id/pedidos (consulta unica do experimento 04) - 1a execucao ====='
EXPLAIN (ANALYZE, BUFFERS)
SELECT p.id AS pedido_id, p.status, p.criado_em, ip.id AS item_id, ip.produto_id, ip.quantidade, ip.preco_unitario_centavos, pr.nome AS produto_nome
FROM pedidos p LEFT JOIN itens_pedido ip ON ip.pedido_id = p.id LEFT JOIN produtos pr ON pr.id = ip.produto_id
WHERE p.cliente_id = 54321 ORDER BY p.criado_em DESC, p.id DESC, ip.id;

\echo
\echo '===== GET /clientes/:id/pedidos (consulta unica do experimento 04) - 2a execucao ====='
EXPLAIN (ANALYZE, BUFFERS)
SELECT p.id AS pedido_id, p.status, p.criado_em, ip.id AS item_id, ip.produto_id, ip.quantidade, ip.preco_unitario_centavos, pr.nome AS produto_nome
FROM pedidos p LEFT JOIN itens_pedido ip ON ip.pedido_id = p.id LEFT JOIN produtos pr ON pr.id = ip.produto_id
WHERE p.cliente_id = 54321 ORDER BY p.criado_em DESC, p.id DESC, ip.id;

\echo
\echo '===== GET /pedidos?status= (contagem) - 1a execucao ====='
EXPLAIN (ANALYZE, BUFFERS)
SELECT count(*) AS total FROM pedidos WHERE status = 'pago';

\echo
\echo '===== GET /pedidos?status= (contagem) - 2a execucao ====='
EXPLAIN (ANALYZE, BUFFERS)
SELECT count(*) AS total FROM pedidos WHERE status = 'pago';

\echo
\echo '===== GET /pedidos?status=&pagina=800 (pagina) - 1a execucao ====='
EXPLAIN (ANALYZE, BUFFERS)
SELECT * FROM pedidos WHERE status = 'pago' ORDER BY criado_em DESC, id DESC LIMIT 20 OFFSET 15980;

\echo
\echo '===== GET /pedidos?status=&pagina=800 (pagina) - 2a execucao ====='
EXPLAIN (ANALYZE, BUFFERS)
SELECT * FROM pedidos WHERE status = 'pago' ORDER BY criado_em DESC, id DESC LIMIT 20 OFFSET 15980;

\echo
\echo '===== GET /produtos/busca?q=cadeira - 1a execucao ====='
EXPLAIN (ANALYZE, BUFFERS)
SELECT * FROM produtos WHERE nome ILIKE '%' || 'cadeira' || '%' ORDER BY nome, id LIMIT 20;

\echo
\echo '===== GET /produtos/busca?q=cadeira - 2a execucao ====='
EXPLAIN (ANALYZE, BUFFERS)
SELECT * FROM produtos WHERE nome ILIKE '%' || 'cadeira' || '%' ORDER BY nome, id LIMIT 20;

\echo
\echo '===== GET /relatorios/vendas-por-dia (7 dias) - 1a execucao ====='
EXPLAIN (ANALYZE, BUFFERS)
SELECT p.id AS pedido_id, p.criado_em, p.observacoes, i.quantidade, i.preco_unitario_centavos
FROM pedidos p JOIN itens_pedido i ON i.pedido_id = p.id
WHERE p.criado_em::date BETWEEN '2024-06-01' AND '2024-06-07' AND p.status <> 'cancelado';

\echo
\echo '===== GET /relatorios/vendas-por-dia (7 dias) - 2a execucao ====='
EXPLAIN (ANALYZE, BUFFERS)
SELECT p.id AS pedido_id, p.criado_em, p.observacoes, i.quantidade, i.preco_unitario_centavos
FROM pedidos p JOIN itens_pedido i ON i.pedido_id = p.id
WHERE p.criado_em::date BETWEEN '2024-06-01' AND '2024-06-07' AND p.status <> 'cancelado';

\echo
\echo '===== GET /relatorios/top-produtos?limite=10 - 1a execucao ====='
EXPLAIN (ANALYZE, BUFFERS)
SELECT pr.id, pr.nome, pr.categoria, sum(i.quantidade) AS unidades, sum(i.quantidade * i.preco_unitario_centavos) AS receita_centavos
FROM itens_pedido i JOIN pedidos p ON p.id = i.pedido_id JOIN produtos pr ON pr.id = i.produto_id
WHERE p.status <> 'cancelado' GROUP BY pr.id, pr.nome, pr.categoria ORDER BY receita_centavos DESC, pr.id LIMIT 10;

\echo
\echo '===== GET /relatorios/top-produtos?limite=10 - 2a execucao ====='
EXPLAIN (ANALYZE, BUFFERS)
SELECT pr.id, pr.nome, pr.categoria, sum(i.quantidade) AS unidades, sum(i.quantidade * i.preco_unitario_centavos) AS receita_centavos
FROM itens_pedido i JOIN pedidos p ON p.id = i.pedido_id JOIN produtos pr ON pr.id = i.produto_id
WHERE p.status <> 'cancelado' GROUP BY pr.id, pr.nome, pr.categoria ORDER BY receita_centavos DESC, pr.id LIMIT 10;
