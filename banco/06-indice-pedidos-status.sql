-- Listagem de pedidos por status: filtro, ordenação e colunas devolvidas no mesmo índice.
CREATE INDEX idx_pedidos_status_data_id
ON pedidos (status, criado_em DESC, id DESC) INCLUDE (cliente_id);

-- Index-only scan só evita a leitura da tabela se o mapa de visibilidade estiver preenchido.
VACUUM (ANALYZE) pedidos;
