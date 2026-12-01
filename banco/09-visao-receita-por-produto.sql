-- Unidades e receita por produto (pedidos cancelados fora), calculadas uma vez na criação do banco.
-- Se pedidos ou itens mudarem, é preciso atualizar: REFRESH MATERIALIZED VIEW CONCURRENTLY mv_receita_por_produto;
CREATE MATERIALIZED VIEW mv_receita_por_produto AS
SELECT pr.id, pr.nome, pr.categoria,
       sum(i.quantidade) AS unidades,
       sum(i.quantidade * i.preco_unitario_centavos) AS receita_centavos
FROM itens_pedido i
JOIN pedidos p ON p.id = i.pedido_id
JOIN produtos pr ON pr.id = i.produto_id
WHERE p.status <> 'cancelado'
GROUP BY pr.id, pr.nome, pr.categoria;

CREATE UNIQUE INDEX idx_mv_receita_por_produto_id ON mv_receita_por_produto (id);
CREATE INDEX idx_mv_receita_por_produto_ranking ON mv_receita_por_produto (receita_centavos DESC, id);
ANALYZE mv_receita_por_produto;
