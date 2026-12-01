#!/usr/bin/env bash
# Roda um arquivo .sql no banco do compose e salva a saída, com commit e data no cabeçalho.
#
#   diagnosticos/coletar.sh diagnosticos/consultas-antes.sql diagnosticos/explain-antes.txt
set -euo pipefail
cd "$(dirname "$0")/.."

if [[ $# -ne 2 ]]; then
  echo "uso: diagnosticos/coletar.sh <arquivo.sql> <saida.txt>" >&2
  exit 2
fi

{
  echo "# data: $(date '+%Y-%m-%d %H:%M:%S %z')"
  echo "# commit: $(git rev-parse --short HEAD)"
  echo "# entrada: $1"
  echo
  docker compose exec -T banco psql -U loja -d loja -f - < "$1"
} > "$2" 2>&1

echo "Saída salva em $2"
