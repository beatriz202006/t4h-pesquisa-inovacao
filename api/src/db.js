const { Pool } = require('pg');

const config = {
  host: process.env.DB_HOST || 'localhost',
  port: Number(process.env.DB_PORT || 5432),
  user: process.env.DB_USER || 'loja',
  database: process.env.DB_NAME || 'loja',
  max: Number(process.env.DB_POOL_MAX || 10),
};

const pool = new Pool(config);

// Erro numa conexão ociosa não pode derrubar o processo.
pool.on('error', (erro) => console.error('erro no pool do banco:', erro.message));

async function consultar(sql, parametros = []) {
  const resultado = await pool.query(sql, parametros);
  return resultado.rows;
}

module.exports = { consultar };
