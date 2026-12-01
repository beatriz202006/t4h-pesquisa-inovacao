// Compara duas instâncias da API (referência e candidata) em milhares de URLs.
// Vai além dos 42 casos do contrato: sorteia as mesmas rotas e faixas do teste de carga.
//
//   node validacao/equivalencia.js <url-referencia> <url-candidata> [quantidade]
//
// Status HTTP e corpo (campos, valores e ordem) precisam ser idênticos.

const [, , REF, CAND, QTD = '3000'] = process.argv;
if (!REF || !CAND) {
  console.error('uso: node validacao/equivalencia.js <url-referencia> <url-candidata> [quantidade]');
  process.exit(2);
}

let estado = 12345;
function aleatorio() {
  estado = (estado + 0x6d2b79f5) >>> 0;
  let t = estado;
  t = Math.imul(t ^ (t >>> 15), t | 1);
  t ^= t + Math.imul(t ^ (t >>> 7), t | 61);
  return ((t ^ (t >>> 14)) >>> 0) / 4294967296;
}
const inteiro = (min, max) => min + Math.floor(aleatorio() * (max - min + 1));
const escolher = (lista) => lista[inteiro(0, lista.length - 1)];

const TERMOS = ['cadeira', 'mesa', 'lumin', 'teclado', 'monitor', 'ergo', 'sem fio', 'portatil', 'modelo 12', 'slim', 'reforcada', 'webcam', 'ERGO', 'Mesa Pro', 'xyz', 'modelo 19999', '%', '_', 'a b'];
const STATUS = ['pago', 'entregue', 'cancelado', 'pendente', 'invalido'];
const PRIMEIRO = Date.UTC(2024, 0, 1);
const dia = (n) => new Date(PRIMEIRO + n * 86400000).toISOString().slice(0, 10);

const GERADORES = [
  () => `/clientes/${inteiro(1, 100010)}`,
  () => `/clientes?email=cliente${inteiro(1, 100010)}%40exemplo.com`,
  () => `/clientes?email=Cliente${inteiro(1, 100010)}%40EXEMPLO.com`,
  () => `/clientes/${inteiro(1, 100010)}/pedidos`,
  () => `/pedidos?status=${escolher(STATUS)}&pagina=${inteiro(0, 1100)}`,
  () => `/pedidos?status=${escolher(STATUS)}&pagina=${inteiro(10000, 16000)}`,
  () => `/produtos/busca?q=${encodeURIComponent(escolher(TERMOS))}`,
  () => {
    const inicio = inteiro(-5, 730);
    return `/relatorios/vendas-por-dia?inicio=${dia(inicio)}&fim=${dia(inicio + inteiro(0, 33))}`;
  },
  () => `/relatorios/top-produtos?limite=${escolher([1, 5, 10, 25, 50, 51, 0])}`,
  () => '/relatorios/top-produtos',
];

async function chamar(base, caminho) {
  const r = await fetch(base + caminho);
  return { status: r.status, corpo: await r.text() };
}

(async () => {
  const total = Number(QTD);
  let diferentes = 0;
  const porRota = new Map();
  for (let i = 0; i < total; i += 1) {
    const caminho = GERADORES[i % GERADORES.length]();
    const [a, b] = await Promise.all([chamar(REF, caminho), chamar(CAND, caminho)]);
    const rota = caminho.split('?')[0].replace(/\d+/g, ':n');
    porRota.set(rota, (porRota.get(rota) || 0) + 1);
    if (a.status !== b.status || a.corpo !== b.corpo) {
      diferentes += 1;
      if (diferentes <= 5) console.log(`DIFERENTE ${caminho}\n  ref: ${a.status} ${a.corpo.slice(0, 120)}\n  cand: ${b.status} ${b.corpo.slice(0, 120)}`);
    }
  }
  console.log([...porRota.entries()].map(([r, n]) => `${String(n).padStart(5)}  ${r}`).join('\n'));
  console.log(diferentes === 0
    ? `\nEquivalência: ${total} URLs, respostas idênticas (status e corpo byte a byte).`
    : `\nEquivalência QUEBRADA: ${diferentes} de ${total} URLs diferem.`);
  process.exit(diferentes === 0 ? 0 : 1);
})();
