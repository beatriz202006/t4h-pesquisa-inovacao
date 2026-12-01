-- Consultas que mais gastaram tempo no banco durante a carga, ordenadas pelo tempo total.
-- Pré-requisito: docker-compose.diag.yml (veja o cabeçalho dele).
\pset footer off
\x off
SELECT left(regexp_replace(query, '\s+', ' ', 'g'), 110) AS consulta,
       calls AS chamadas,
       round(total_exec_time::numeric, 0) AS tempo_total_ms,
       round((100 * total_exec_time / sum(total_exec_time) OVER ())::numeric, 1) AS pct_do_total,
       round(mean_exec_time::numeric, 2) AS media_ms,
       rows AS linhas
FROM pg_stat_statements
WHERE dbid = (SELECT oid FROM pg_database WHERE datname = 'loja')
  AND query NOT ILIKE '%pg_stat_statements%'
ORDER BY total_exec_time DESC
LIMIT 15;
