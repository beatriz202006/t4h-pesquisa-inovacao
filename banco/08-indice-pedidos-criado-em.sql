-- Relatório de vendas por dia: filtro por intervalo de datas em pedidos.criado_em.
CREATE INDEX idx_pedidos_criado_em ON pedidos (criado_em);
ANALYZE pedidos;
