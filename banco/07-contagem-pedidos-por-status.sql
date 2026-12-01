-- Total de pedidos por status, calculado uma vez na criação do banco.
-- Se os pedidos mudarem, é preciso atualizar: REFRESH MATERIALIZED VIEW CONCURRENTLY mv_pedidos_por_status;
CREATE MATERIALIZED VIEW mv_pedidos_por_status AS
SELECT status, count(*) AS total
FROM pedidos
GROUP BY status;

CREATE UNIQUE INDEX idx_mv_pedidos_por_status ON mv_pedidos_por_status (status);
