// Peças comuns do teste local: banco (API do Supabase), código dos nós do n8n e chamada ao Claude pela assinatura.
const fs = require('fs');
const os = require('os');
const path = require('path');
const { spawn } = require('child_process');

const RAIZ = path.join(__dirname, '..');
const PROJETO = 'fqxumqlfbynogzzgiwql';
const TOKEN = () => fs.readFileSync(path.join(os.homedir(), '.config/olden/supabase_token'), 'utf8').trim();

// Executa SQL no banco da Olden (mesmo usuário postgres que o n8n usa). $1 vira um texto seguro.
async function sql(query, param) {
  if (param !== undefined) {
    const s = typeof param === 'string' ? param : JSON.stringify(param);
    let tag = 'p'; while (s.includes('$' + tag + '$')) tag += 'x';
    query = query.split('$1').join('$' + tag + '$' + s + '$' + tag + '$');
  }
  for (let tentativa = 1; ; tentativa++) {
    const r = await fetch(`https://api.supabase.com/v1/projects/${PROJETO}/database/query`, {
      method: 'POST', headers: { Authorization: 'Bearer ' + TOKEN(), 'Content-Type': 'application/json' },
      body: JSON.stringify({ query }),
    });
    const t = await r.text();
    if (r.ok) return JSON.parse(t);
    // 429, 5xx ou página HTML (instabilidade do gateway da API): espera e tenta de novo
    if ((r.status === 429 || r.status >= 500 || /^\s*</.test(t)) && tentativa < 5) { await new Promise((ok) => setTimeout(ok, 2000 * tentativa)); continue; }
    let m = t; try { m = JSON.parse(t).message || t; } catch (e) { /* texto puro */ }
    throw new Error(String(m).replace(/^Failed to run sql query:\s*/, '').replace(/^ERROR:\s+\w+:\s*/, '').slice(0, 400));
  }
}

// Workflows gerados pelo repositório (os mesmos que estão publicados no n8n)
const workflow = (arquivo) => JSON.parse(fs.readFileSync(path.join(RAIZ, arquivo), 'utf8'));
const no = (wf, nome) => wf.nodes.find((n) => n.name === nome);

// Roda o código de um nó Code do n8n com $json, $input e $('Nó') simulados
function rodarCodigo(codigo, { json = {}, itens, nos = {} } = {}) {
  const entrada = itens || [{ json }];
  const $ = (nome) => {
    const v = nos[nome];
    const lista = v === undefined ? [] : (Array.isArray(v) ? v : [{ json: v }]);
    return { first: () => lista[0], all: () => lista, isExecuted: v !== undefined };
  };
  const $input = { all: () => entrada, first: () => entrada[0] };
  return new Function('$json', '$input', '$', codigo)(entrada[0].json, $input, $);
}

// Chama o Claude pela assinatura (comando claude, sem CLAUDE.md, memória, hooks ou ferramentas do Claude Code).
// Devolve { texto, ferramentas: [{nome, entrada}], turnos, uso, erro }.
const PASTA_VAZIA = fs.mkdtempSync(path.join(os.tmpdir(), 'olden-claude-'));
function claude({ sistema, mensagem, modelo = 'sonnet', esforco, mcp, ferramentas = [], maxTurnos = 1, timeoutMs = 300000 }) {
  return new Promise((ok) => {
    const arqSistema = path.join(PASTA_VAZIA, 'sis-' + process.pid + '-' + Math.random().toString(36).slice(2) + '.txt');
    fs.writeFileSync(arqSistema, sistema);
    const args = ['-p', '--model', modelo, '--system-prompt-file', arqSistema, '--tools', '', '--setting-sources', '',
      '--disable-slash-commands', '--no-session-persistence', '--output-format', 'stream-json', '--verbose',
      '--max-turns', String(maxTurnos), '--strict-mcp-config'];
    if (esforco) args.push('--effort', esforco);
    let arqMcp;
    if (mcp) {
      arqMcp = arqSistema.replace('sis-', 'mcp-').replace('.txt', '.json');
      fs.writeFileSync(arqMcp, JSON.stringify(mcp));
      args.push('--mcp-config', arqMcp, '--allowedTools', ...ferramentas);
    }
    const env = { ...process.env, CLAUDE_CODE_DISABLE_CLAUDE_MDS: '1', CLAUDE_CODE_DISABLE_AUTO_MEMORY: '1' };
    const p = spawn('claude', args, { cwd: PASTA_VAZIA, env });
    let saida = '', erroTxt = '';
    const timer = setTimeout(() => p.kill('SIGKILL'), timeoutMs);
    p.stdout.on('data', (d) => (saida += d));
    p.stderr.on('data', (d) => (erroTxt += d));
    p.on('close', (codigo) => {
      clearTimeout(timer);
      fs.rmSync(arqSistema, { force: true }); if (arqMcp) fs.rmSync(arqMcp, { force: true });
      const r = { texto: '', ferramentas: [], turnos: 0, uso: null, erro: null };
      for (const linha of saida.split('\n')) {
        let ev; try { ev = JSON.parse(linha); } catch (e) { continue; }
        if (ev.type === 'assistant') for (const c of (ev.message?.content || [])) if (c.type === 'tool_use') r.ferramentas.push({ nome: c.name.replace(/^mcp__olden__/, ''), entrada: c.input });
        if (ev.type === 'result') {
          r.texto = ev.result || ''; r.turnos = ev.num_turns; r.uso = { ...ev.usage, custo_api_usd: ev.total_cost_usd };
          if (ev.is_error || ev.subtype !== 'success') r.erro = ev.subtype + (ev.result ? ': ' + String(ev.result).slice(0, 200) : '');
        }
      }
      if (!r.texto && !r.erro) r.erro = 'sem resposta (código ' + codigo + '): ' + erroTxt.slice(0, 300);
      ok(r);
    });
    p.stdin.end(mensagem);
  });
}

module.exports = { sql, workflow, no, rodarCodigo, claude, RAIZ };
