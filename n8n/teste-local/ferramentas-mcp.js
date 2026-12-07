// Servidor MCP (stdio) com as ferramentas da Lia, lidas do workflow "1. Núcleo do agente" gerado pelo repositório:
// mesmo nome, mesma descrição, mesmos parâmetros ($fromAI) e mesmo SQL que o n8n executa.
// Variáveis: CONVERSA_ID, MENSAGEM (a mensagem atual do cliente, usada por chamar_equipe), SESSAO.
const { sql, workflow } = require('./lib');

const nucleo = workflow('1-nucleo-agente.json');
const ferramentas = {};
for (const n of nucleo.nodes.filter((x) => x.type.endsWith('postgresTool'))) {
  const expr = String(n.parameters.options.queryReplacement).replace(/^=\{\{/, '').replace(/\}\}$/, '');
  const props = {}; const req = [];
  for (const m of expr.matchAll(/\$fromAI\('([^']+)',\s*'((?:[^'\\]|\\.)*)',\s*'(\w+)'\)/g)) {
    props[m[1]] = { type: m[3] === 'number' ? 'number' : 'string', description: m[2].replace(/\\'/g, "'") };
    req.push(m[1]);
  }
  ferramentas[n.name] = {
    descricao: n.parameters.toolDescription, props, req, query: n.parameters.query,
    // expressão do n8n que monta o $1, avaliada com os argumentos que a IA mandou
    montar: new Function('$fromAI', '$json', 'return (' + expr + ');'),
  };
}

const json = { conversa_id: process.env.CONVERSA_ID, mensagem: process.env.MENSAGEM || '', sessao: process.env.SESSAO || '' };
const responder = (id, result) => process.stdout.write(JSON.stringify({ jsonrpc: '2.0', id, result }) + '\n');

async function tratar(msg) {
  if (msg.method === 'initialize') {
    return responder(msg.id, { protocolVersion: msg.params?.protocolVersion || '2025-06-18', capabilities: { tools: {} }, serverInfo: { name: 'olden', version: '1.0.0' } });
  }
  if (msg.method === 'tools/list') {
    return responder(msg.id, { tools: Object.entries(ferramentas).map(([name, f]) => ({
      name, description: f.descricao, inputSchema: { type: 'object', properties: f.props, required: f.req } })) });
  }
  if (msg.method === 'tools/call') {
    const f = ferramentas[msg.params.name]; const args = msg.params.arguments || {};
    try {
      if (!f) throw new Error('ferramenta desconhecida');
      const p = f.montar((nome) => args[nome], json);
      const linhas = await sql(f.query, p);
      return responder(msg.id, { content: [{ type: 'text', text: JSON.stringify(linhas) }] });
    } catch (e) {
      return responder(msg.id, { content: [{ type: 'text', text: 'Erro: ' + String(e.message).replace(/^SQL \d+: /, '').slice(0, 500) }], isError: true });
    }
  }
  if (msg.id !== undefined) responder(msg.id, {});
}

let buffer = '';
process.stdin.on('data', (d) => {
  buffer += d;
  let i;
  while ((i = buffer.indexOf('\n')) >= 0) {
    const linha = buffer.slice(0, i).trim(); buffer = buffer.slice(i + 1);
    if (linha) { try { tratar(JSON.parse(linha)); } catch (e) { /* ignora linha inválida */ } }
  }
});
