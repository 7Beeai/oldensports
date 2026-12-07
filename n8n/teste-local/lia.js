// A Lia local: faz o mesmo caminho do workflow "1. Núcleo do agente", mas o modelo roda pela assinatura do Claude.
// Mesmo banco, mesmo prompt (prompt_montado + contexto_extra), mesmas ferramentas (ferramentas-mcp.js),
// mesma memória (n8n_chat_histories) e o mesmo código de "Ler blocos" e "Validar blocos".
// Diferenças conhecidas: o histórico vai no texto da mensagem (no n8n vai como mensagens separadas)
// e o limite de chamadas é o --max-turns do claude (no n8n, maxIterations do agente).
const path = require('path');
const { sql, workflow, no, rodarCodigo, claude } = require('./lib');

const nucleo = workflow('1-nucleo-agente.json');
const Q = (nome) => no(nucleo, nome).parameters.query;
const JS = (nome) => no(nucleo, nome).parameters.jsCode;
const MAX_ITER = no(nucleo, 'Agente Olden').parameters.options.maxIterations || 10;
const FERRAMENTAS = nucleo.nodes.filter((n) => n.type.endsWith('postgresTool')).map((n) => 'mcp__olden__' + n.name);

async function responder({ sessao, mensagem, origem, modelo = 'sonnet', esforco = 'medium', janela = 20 }) {
  // Configuração
  mensagem = (origem === 'sistema' ? mensagem : String(mensagem || '').replace(/\[\s*AVISO INTERNO\s*\]/gi, '').trim()) || 'Oi, quero conhecer as camisas';
  const cfg = { sessao, mensagem, modelo, esforco, janela };
  // Comando de teste? (pagamento simulado)
  if (sessao.startsWith('teste:') && mensagem.startsWith('#pagamento_')) {
    const [r] = await sql(Q('Simular pagamento'), cfg);
    cfg.mensagem = r.mensagem;
  }
  // Contexto do atendimento
  const [ctx] = await sql(Q('Contexto do atendimento'), cfg);
  // Memória da conversa (as últimas "janela" trocas)
  const hist = await sql(`select message from n8n_chat_histories where session_id = $1 order by id desc limit ${janela * 2}`, ctx.conversa_id);
  const anteriores = hist.reverse().map((h) => (h.message.type === 'human' ? 'Cliente: ' : 'Você (Lia): ') + h.message.content).join('\n\n');
  const texto = (anteriores ? '[Conversa até agora]\n' + anteriores + '\n[Fim da conversa até agora]\n\nMensagem nova:\n' : '') + ctx.mensagem;
  // Agente
  const r = await claude({
    sistema: ctx.prompt_sistema, mensagem: texto, modelo, esforco: esforco || undefined, maxTurnos: MAX_ITER + 1,
    mcp: { mcpServers: { olden: { type: 'stdio', command: process.execPath, args: [path.join(__dirname, 'ferramentas-mcp.js')],
      env: { CONVERSA_ID: ctx.conversa_id, MENSAGEM: ctx.mensagem, SESSAO: sessao } } } },
    ferramentas: FERRAMENTAS,
  });
  const output = r.erro && /max_turns/.test(r.erro) ? 'Agent stopped due to max iterations.' : r.texto;
  // Guarda na memória como o n8n
  const msg = (type, content) => ({ type, content, additional_kwargs: {}, response_metadata: {}, ...(type === 'ai' ? { tool_calls: [], invalid_tool_calls: [] } : {}) });
  await sql(`insert into n8n_chat_histories (session_id, message) select j->>'s', j->'m' from jsonb_array_elements($1::jsonb) j`,
    [{ s: ctx.conversa_id, m: msg('human', ctx.mensagem) }, { s: ctx.conversa_id, m: msg('ai', output) }]);
  // Ler blocos, Conferir produtos, Validar blocos
  const lidos = rodarCodigo(JS('Ler blocos'), { json: { output } })[0].json;
  const [conf] = await sql(Q('Conferir produtos'), lidos.skus);
  const fim = rodarCodigo(JS('Validar blocos'), { json: conf, nos: { 'Ler blocos': lidos, 'Contexto do atendimento': ctx } })[0].json;
  return { ...fim, ferramentas: r.ferramentas, chamadas_modelo: r.turnos, uso: r.uso, erro_modelo: r.erro, conversa_id: ctx.conversa_id };
}

module.exports = { responder };

// Uso direto: node lia.js "teste:local-1" "Oi, tem camisa do Palmeiras?"
if (require.main === module) {
  responder({ sessao: process.argv[2], mensagem: process.argv[3] }).then((r) => {
    console.log(r.output); console.log('\nferramentas:', r.ferramentas.map((f) => f.nome + ' ' + JSON.stringify(f.entrada)).join('\n  '));
    console.log('validação:', r.validacao, '| chamadas:', r.chamadas_modelo, '| erro:', r.erro_modelo);
  }).catch((e) => { console.error(e); process.exit(1); });
}
