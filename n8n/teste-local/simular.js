// Simulador local: a mesma lógica dos workflows 6, 6b e 6c (personas, cliente, avaliadora), com tudo rodando
// pela assinatura do Claude. Grava em sim_personas e sim_conversas, então os resumos (sim_resumo etc.) funcionam igual.
// Uso: node simular.js [n=5] [turnos=10] [paralelo=3] [modelo=sonnet]
//   ex.: node simular.js 20 10 4
const fs = require('fs');
const path = require('path');
const { sql, workflow, no, rodarCodigo, claude } = require('./lib');
const { responder } = require('./lia');

// Opcional: --personas sim-XXXX repete as mesmas personas de uma rodada anterior (comparação justa entre versões)
const args = process.argv.slice(2);
const iP = args.indexOf('--personas'); const REPETIR = iP >= 0 ? args.splice(iP, 2)[1] : null;
const [N = 5, TURNOS = 10, PARALELO = 3, MODELO = 'sonnet'] = args;
const js = (f) => fs.readFileSync(path.join(__dirname, '..', 'build', 'simulador', f), 'utf8');
const w6 = workflow('6-simulador-clientes.json'), w6c = workflow('6c-simulador-conversa.json');
const MODELO_SIMULADOR = 'sonnet'; // personas, cliente e avaliadora (no n8n: Haiku, Haiku e Sonnet)
const log = (...a) => console.log(new Date().toLocaleTimeString('pt-BR'), ...a);

async function conversa(base) {
  let s = base;
  for (;;) {
    // Montar fala do cliente -> Cliente simulado -> Ler fala do cliente
    const comPrompt = rodarCodigo(js('montar-fala.js'), { json: s })[0].json;
    const c = await claude({ sistema: 'Siga as instruções do usuário.', mensagem: comPrompt.prompt_cliente, modelo: MODELO_SIMULADOR });
    const fala = rodarCodigo(js('ler-fala.js'), { json: { text: c.texto, error: c.erro }, nos: { 'Montar fala do cliente': comPrompt } })[0].json;
    if (!fala.continua) return rodarCodigo(js('fim-conversa.js'), { json: fala })[0].json;
    // Lia responde (como o n8n: a resposta da Lia ou o erro)
    let r;
    try { r = await responder({ sessao: fala.sessao, mensagem: fala.mensagem, modelo: s.cfg.modelo_local, esforco: fala.esforco, janela: fala.janela }); }
    catch (e) { r = { error: String(e.message) }; }
    s = rodarCodigo(js('registrar-turno.js'), { json: r, nos: { 'Ler fala do cliente': fala } })[0].json;
    log(`  ${s.sessao} turno ${s.turno}: ${(r.ferramentas || []).map((f) => f.nome).join(', ') || 'sem ferramentas'}${r.erro_modelo ? ' | ERRO ' + r.erro_modelo : ''}`);
    if (!(s.turno < s.cfg.max_turnos)) return { ...s, desfecho: 'limite_de_turnos' };
  }
}

async function avaliar(s) {
  const [f] = await sql(no(w6c, 'Fatos no banco').parameters.query, s);
  const mont = rodarCodigo(js('montar-avaliacao.js'), { itens: [{ json: f }] });
  const j = await claude({ sistema: 'Siga as instruções do usuário.', mensagem: mont[0].json.prompt_juiz, modelo: MODELO_SIMULADOR });
  const lido = rodarCodigo(js('ler-avaliacao.js'), { itens: [{ json: { text: j.texto } }], nos: { 'Montar avaliação': mont } })[0].json;
  await sql(no(w6c, 'Salvar conversa').parameters.query, lido);
  await sql(no(w6c, 'Devolver estoque desta conversa').parameters.query, s.sessao);
  return lido;
}

(async () => {
  // O que simular (como se viesse pela URL)
  const pedidos = rodarCodigo(js('o-que-simular.js'), { nos: { 'Iniciar pela URL': { query: { n: N, turnos: TURNOS, modelo: 'assinatura/' + MODELO } } } });
  for (const p of pedidos) p.json.cfg.modelo_local = MODELO;
  log(`rodada ${pedidos[0].json.rodada}: ${N} conversas, até ${TURNOS} turnos, ${PARALELO} ao mesmo tempo, Lia em ${MODELO}`);
  // Criar personas (ou repetir as de uma rodada anterior, na mesma ordem)
  let personas;
  if (REPETIR) {
    const antigas = await sql(`select combinacao, persona from sim_personas where rodada = $1 order by id`, REPETIR);
    if (antigas.length < pedidos.length) throw new Error(`a rodada ${REPETIR} tem só ${antigas.length} personas`);
    pedidos.forEach((p, i) => { p.json.combinacao = antigas[i].combinacao; });
    personas = antigas.slice(0, pedidos.length).map((a) => ({ texto: JSON.stringify(a.persona) }));
    log(`repetindo as personas da rodada ${REPETIR}`);
  } else {
    personas = await Promise.all(pedidos.map((p) => claude({ sistema: 'Siga as instruções do usuário.', mensagem: p.json.prompt_persona, modelo: MODELO_SIMULADOR })));
  }
  const lidas = rodarCodigo(js('ler-personas.js'), { itens: personas.map((r) => ({ json: { text: r.texto, error: r.erro } })), nos: { 'O que simular': pedidos } });
  const fila = [];
  for (const it of lidas) {
    // o-que-simular usa "modelo" da URL; guardamos o modelo local no cfg para o registro
    const [r] = await sql(no(w6, 'Salvar personas').parameters.query, it.json);
    fila.push(r.s);
  }
  // Conversas, PARALELO por vez
  const resultados = [];
  let proxima = 0;
  await Promise.all(Array.from({ length: Number(PARALELO) }, async () => {
    while (proxima < fila.length) {
      const base = fila[proxima++];
      log(`início ${base.sessao} (${base.combinacao.intencao}; ${base.combinacao.desafio})`);
      try {
        let s = await conversa(base);
        if (!Array.isArray(s.historico)) s = { ...base, desfecho: 'erro' };
        const a = await avaliar(s);
        resultados.push(a);
        log(`fim ${base.sessao}: ${a.desfecho}, nota ${a.nota_geral}, ${a.aprovado ? 'aprovada' : 'REPROVADA'}`);
      } catch (e) { log(`ERRO ${base.sessao}: ${e.message}`); }
    }
  }));
  const [resumo] = await sql(`select * from sim_resumo where rodada = $1`, pedidos[0].json.rodada);
  console.log('\nRESUMO', JSON.stringify(resumo, null, 1));
})().catch((e) => { console.error(e); process.exit(1); });
