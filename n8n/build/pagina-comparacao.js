// Página "lado a lado" (workflow 4, nó "Montar comparação"). Abre pelo botão do WhatsApp, então é feita
// primeiro para a tela do celular. Recebe $json.comparacao = comparar_produtos(a, b).
// Visual: o do site da Olden (Montserrat, cantos retos, faixa preta, preço em vermelho, botão preto).
// O centro da página são as fotos das duas peças lado a lado, com zoom: de longe as versões se parecem,
// a diferença aparece de perto (escudo, logo, gola).
const esc = (v) => String(v ?? '').replace(/[&<>"']/g, (c) => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[c]));
const brl = (v) => (v == null ? '' : 'R$ ' + Number(v).toFixed(2).replace('.', ','));
// Tira o rótulo que já está no título da linha ("Material: 100% Poliéster" ou "Material 100% Poliéster")
const semRotulo = (v) => String(v || '').replace(/^[^:]{0,20}:\s*/, '').replace(/^(material|composi[cç][aã]o)\s+/i, '').trim();
const chave = (v) => semRotulo(v).toLowerCase().normalize('NFD').replace(/[̀-ͯ]/g, '').replace(/[^a-z0-9]+/g, ' ').trim();
const ps = (($json.comparacao || {}).produtos) || [];
const LOGO = 'https://images.tcdn.com.br/img/img_prod/1445347/1796128089_eadb43fcd2dcf0ea.png';

let corpo;
let dados = '{"nomes":[],"slides":[]}';
if (ps.length !== 2) {
  corpo = '<main><p class="vazio">Não encontrei essas duas peças. Volte ao WhatsApp e peça de novo a comparação.</p></main>';
} else {
  const [a, b] = ps;
  const mesmoModelo = a.modelo && b.modelo && a.modelo.toLowerCase() === b.modelo.toLowerCase();
  const rotulo = (p) => (mesmoModelo && p.versao ? p.versao : p.nome);
  // Cada foto pode vir com o assunto (frente, modelo, escudo, logo, gola...). Com assunto, só ficam lado a lado
  // as fotos que mostram a mesma coisa nas duas peças; as outras vão para "Outros detalhes", com legenda.
  // Sem assunto (peça ainda não classificada), as fotos são pareadas pela ordem, como antes.
  const NOMES = { frente: 'Frente', modelo: 'No corpo', modelo_costas: 'No corpo, de costas', conjunto: 'Frente e costas', outro: 'Outra foto', costas: 'Costas', escudo: 'Escudo', logo: 'Logo da marca', gola: 'Gola', manga: 'Manga', barra: 'Barra', tecido: 'Tecido', etiqueta: 'Etiqueta', detalhe: 'Detalhe' };
  const fotos = (p) => ((p.imagens || []).length ? p.imagens : [p.imagem])
    .map((f) => (typeof f === 'string' ? { url: f } : (f || {})))
    .filter((f) => /^https?:\/\//.test(f.url || '')).slice(0, 8);
  const fa = fotos(a), fb = fotos(b);
  const classificado = fa.some((f) => f.assunto) && fb.some((f) => f.assunto);
  const slides = [];   // { t: legenda, f: [url da peça A ou null, url da peça B ou null] }
  if (classificado) {
    const usadasB = new Set();
    const sobraA = [];
    fa.forEach((f) => {
      const j = f.assunto ? fb.findIndex((g, k) => !usadasB.has(k) && g.assunto === f.assunto) : -1;
      if (j >= 0) { usadasB.add(j); slides.push({ t: NOMES[f.assunto] || '', f: [f.url, fb[j].url], par: true }); }
      else sobraA.push(f);
    });
    sobraA.forEach((f) => slides.push({ t: NOMES[f.assunto] || 'Detalhe', f: [f.url, null] }));
    fb.forEach((g, k) => { if (!usadasB.has(k)) slides.push({ t: NOMES[g.assunto] || 'Detalhe', f: [null, g.url] }); });
  } else {
    for (let i = 0; i < Math.max(fa.length, fb.length); i++) slides.push({ t: '', f: [fa[i] ? fa[i].url : null, fb[i] ? fb[i].url : null], par: true });
  }
  dados = JSON.stringify({ nomes: [rotulo(a), rotulo(b)], slides: slides.map((x) => ({ t: x.t, f: x.f })) }).replace(/</g, '\\u003c');

  const cabeca = (p, lado) => '<div class="lado">'
    + '<p class="versao">' + esc(rotulo(p)) + '</p>'
    + '<p class="preco">' + brl(p.preco) + '</p>'
    + (p.preco_pix && p.preco_pix < p.preco ? '<p class="pix">' + brl(p.preco_pix) + ' no pix</p>' : '')
    + (p.parcelamento ? '<p class="parc">ou ' + esc(p.parcelamento) + '</p>' : '')
    + '</div>';

  const celula = (x, n, lado) => '<button type="button" class="foto" data-s="' + n + '" data-lado="' + lado + '" aria-label="Ampliar foto"><img src="' + esc(x.f[lado]) + '" alt="" loading="' + (n ? 'lazy' : 'eager') + '"></button>';
  let galeria = '', outros = '';
  slides.forEach((x, n) => {
    if (x.par && x.f[0] && x.f[1]) {
      galeria += (x.t ? '<p class="legenda">' + esc(x.t) + '</p>' : '') + '<div class="par-fotos">' + celula(x, n, 0) + celula(x, n, 1) + '</div>';
    } else {
      const lado = x.f[0] ? 0 : 1;
      outros += '<figure class="solta">' + celula(x, n, lado) + '<figcaption><b>' + esc(rotulo(lado ? b : a)) + '</b>' + esc(x.t) + '</figcaption></figure>';
    }
  });
  const blocoOutros = outros ? '<h2>Outros detalhes</h2><p class="dica">Fotos que só uma das duas tem.</p><div class="soltas">' + outros + '</div>' : '';

  // Linhas da tabela: só o que as duas fichas informam; destaca as que são diferentes
  const linhas = [
    ['Escudo', a.atributos && a.atributos.escudo, b.atributos && b.atributos.escudo],
    ['Gola', a.atributos && a.atributos.gola, b.atributos && b.atributos.gola],
    ['Manga', a.atributos && a.atributos.manga, b.atributos && b.atributos.manga],
    ['Material', a.atributos && a.atributos.material, b.atributos && b.atributos.material],
  ].filter((l) => l[1] && l[2]);
  const tabela = linhas.map(([nome, va, vb]) => {
    const dif = chave(va) !== chave(vb);
    return '<div class="linha' + (dif ? ' dif' : '') + '"><h3>' + esc(nome) + '</h3>'
      + '<div class="duas"><p>' + esc(semRotulo(va)) + '</p><p>' + esc(semRotulo(vb)) + '</p></div></div>';
  }).join('');
  const chips = (p) => ((p.tamanhos || []).length
    ? p.tamanhos.map((t) => '<span class="chip">' + esc(t) + '</span>').join('')
    : '<span class="esgotado">esgotado</span>');
  const tamanhos = '<div class="linha"><h3>Tamanhos disponíveis</h3><div class="duas"><p class="chips">' + chips(a) + '</p><p class="chips">' + chips(b) + '</p></div></div>';

  const lista = (p) => ((p.detalhes || []).length
    ? '<ul>' + p.detalhes.map((d) => '<li>' + esc(d) + '</li>').join('') + '</ul>'
    : '<p class="sem-ficha">O site não traz a lista de detalhes desta peça.</p>');
  const ficha = ((a.detalhes || []).length || (b.detalhes || []).length)
    ? '<details><summary>Ficha completa</summary><div class="fichas">'
      + '<section><h4>' + esc(rotulo(a)) + '</h4>' + lista(a) + '</section>'
      + '<section><h4>' + esc(rotulo(b)) + '</h4>' + lista(b) + '</section></div></details>'
    : '';

  corpo = '<main>'
    + '<p class="trilha">Comparação</p>'
    + '<h1>' + esc(mesmoModelo ? a.modelo : 'Lado a lado') + '</h1>'
    + '<div class="topo">' + cabeca(a, 0) + cabeca(b, 1) + '</div>'
    + '<h2>De perto</h2><p class="dica">Toque numa foto para ampliar e trocar entre as duas.</p>'
    + '<div class="galeria">' + galeria + '</div>'
    + blocoOutros
    + '<h2>O que muda</h2>'
    + '<div class="tabela"><div class="colunas"><span>' + esc(rotulo(a)) + '</span><span>' + esc(rotulo(b)) + '</span></div>' + tabela + tamanhos + '</div>'
    + ficha
    + '<p class="volta">Gostou de alguma? É só voltar pro WhatsApp e me dizer qual.</p>'
    + '</main>'
    + '<div class="visor" id="visor" hidden><div class="visor-topo"><div class="troca">'
    + '<button type="button" data-v="0"></button><button type="button" data-v="1"></button></div>'
    + '<button type="button" class="fechar" aria-label="Fechar">Fechar</button></div>'
    + '<div class="palco" id="palco"><img id="grande" alt=""></div>'
    + '<div class="visor-pe"><button type="button" class="seta" data-d="-1" aria-label="Foto anterior">&#8249;</button>'
    + '<div class="tracos" id="tracos"></div>'
    + '<button type="button" class="seta" data-d="1" aria-label="Próxima foto">&#8250;</button></div>'
    + '<p class="ajuda">Toque duas vezes na foto para aproximar</p></div>';
}

const css = `
:root{--preto:#141414;--texto:#222;--cinza:#666;--claro:#f5f5f5;--fio:#e2e2e2;--vermelho:#c62828}
*{box-sizing:border-box}
html{-webkit-text-size-adjust:100%}
body{margin:0;font-family:Montserrat,Arial,sans-serif;font-weight:500;font-size:13px;line-height:1.5;color:var(--texto);background:#fff}
button{font:inherit;color:inherit;background:none;border:0;padding:0;cursor:pointer;border-radius:0}
.faixa{background:var(--preto);color:#fff;text-align:center;font-size:11px;letter-spacing:2px;text-transform:uppercase;font-weight:700;padding:9px 12px}
header{display:flex;justify-content:center;align-items:center;height:76px;border-bottom:1px solid var(--fio)}
header img{height:46px;width:auto;display:block}
header b{font-size:22px;font-weight:800;letter-spacing:1px}
main{max-width:880px;margin:0 auto;padding:18px 15px 44px}
.trilha{margin:0;font-size:12px;text-transform:uppercase;letter-spacing:.5px;color:var(--cinza)}
h1{margin:6px 0 16px;font-size:18px;line-height:1.35;font-weight:600;color:var(--texto)}
h2{margin:30px 0 4px;font-size:17px;font-weight:700;color:var(--preto)}
.dica{margin:0 0 12px;color:var(--cinza);font-size:12px}
.topo{display:grid;grid-template-columns:1fr 1fr;border:1px solid var(--preto)}
.lado{padding:12px 12px 13px}
.lado+.lado{border-left:1px solid var(--preto)}
.versao{margin:0 0 6px;font-size:11px;font-weight:700;letter-spacing:2px;text-transform:uppercase;color:var(--preto)}
.preco{margin:0;font-size:19px;font-weight:700;color:var(--vermelho);line-height:1.2}
.pix{margin:3px 0 0;font-size:12.5px;color:var(--texto)}
.parc{margin:1px 0 0;font-size:11.5px;color:var(--cinza)}
.galeria{margin:0 -15px}.par-fotos{margin-bottom:3px}
.par-fotos{display:grid;grid-template-columns:1fr 1fr;gap:3px}
.foto{display:block;aspect-ratio:1/1;background:var(--claro);overflow:hidden;position:relative}
.foto img{width:100%;height:100%;object-fit:cover;display:block}
.foto::after{content:"+";position:absolute;right:6px;bottom:6px;width:24px;height:24px;background:rgba(20,20,20,.82);color:#fff;font-size:17px;line-height:24px;text-align:center;font-weight:500}
.foto.sem::after{display:none}
.legenda{margin:14px 15px 6px;font-size:11px;font-weight:700;letter-spacing:2px;text-transform:uppercase;color:var(--preto)}
.legenda:first-child{margin-top:0}
.soltas{display:grid;grid-template-columns:1fr 1fr;gap:3px;margin:0 -15px}
.solta{margin:0}
.solta figcaption{padding:7px 15px 12px;font-size:12px;color:var(--cinza)}
.solta figcaption b{display:block;font-size:11px;font-weight:700;letter-spacing:2px;text-transform:uppercase;color:var(--preto)}
.troca button:disabled{color:#bbb;cursor:default}
.tabela{margin-top:10px;border-top:1px solid var(--preto)}
.colunas{display:grid;grid-template-columns:1fr 1fr;gap:14px;padding:9px 0;font-size:11px;font-weight:700;letter-spacing:2px;text-transform:uppercase;color:var(--preto);border-bottom:1px solid var(--fio)}
.linha{padding:12px 0 13px;border-bottom:1px solid var(--fio)}
.linha h3{margin:0 0 5px;font-size:11px;font-weight:600;letter-spacing:1.5px;text-transform:uppercase;color:var(--cinza)}
.linha.dif h3{color:var(--vermelho)}
.linha.dif h3::before{content:"";display:inline-block;width:7px;height:7px;background:var(--vermelho);margin-right:7px;vertical-align:1px}
.duas{display:grid;grid-template-columns:1fr 1fr;gap:14px}
.duas p{margin:0;font-size:13px}
.linha.dif .duas p{font-weight:600;color:var(--preto)}
.chips{display:flex;flex-wrap:wrap;gap:6px}
.chip{min-width:34px;height:34px;padding:0 9px;border:1px solid var(--preto);display:inline-flex;align-items:center;justify-content:center;font-size:13px;font-weight:500}
.esgotado{color:var(--cinza)}
details{margin-top:26px;border-top:1px solid var(--preto);border-bottom:1px solid var(--fio)}
summary{padding:15px 0;font-size:15px;font-weight:700;color:var(--preto);cursor:pointer;list-style:none;display:flex;justify-content:space-between;align-items:center}
summary::-webkit-details-marker{display:none}
summary::after{content:"+";font-size:22px;font-weight:400;line-height:1}
details[open] summary::after{content:"\\2212"}
.fichas{display:grid;gap:18px;padding:0 0 18px}
.fichas h4{margin:0 0 6px;font-size:11px;font-weight:700;letter-spacing:2px;text-transform:uppercase}
.fichas ul{margin:0;padding:0;list-style:none}
.fichas li{padding-left:12px;text-indent:-12px;margin:4px 0}
.fichas li::before{content:"- "}
.sem-ficha,.vazio{color:var(--cinza)}
.volta{margin:28px 0 0;padding:15px 12px;background:var(--claro);text-align:center;font-size:13px;color:var(--texto)}
footer{background:var(--preto);color:#fff;text-align:center;padding:18px 12px;font-size:11px;letter-spacing:2px;text-transform:uppercase;font-weight:700}
.visor{position:fixed;inset:0;background:#fff;z-index:9;display:flex;flex-direction:column}
.visor[hidden]{display:none}
.visor-topo{display:flex;align-items:stretch;border-bottom:1px solid var(--preto)}
.troca{flex:1;display:grid;grid-template-columns:1fr 1fr}
.troca button{height:50px;font-size:11px;font-weight:700;letter-spacing:2px;text-transform:uppercase;color:var(--preto);border-right:1px solid var(--preto)}
.troca button.ativo{background:var(--preto);color:#fff}
.fechar{padding:0 16px;font-size:11px;font-weight:700;letter-spacing:2px;text-transform:uppercase}
.palco{flex:1;overflow:auto;-webkit-overflow-scrolling:touch;background:var(--claro);display:flex}
.palco img{width:100%;height:auto;margin:auto;display:block;flex:none;touch-action:manipulation}
.palco.zoom img{width:240%}
.visor-pe{display:flex;align-items:center;justify-content:space-between;padding:6px 6px;border-top:1px solid var(--fio)}
.seta{width:46px;height:44px;font-size:30px;line-height:1;color:var(--preto)}
.tracos{display:flex;gap:7px}
.tracos i{width:26px;height:3px;background:#d4d4d4}
.tracos i.ativo{background:var(--preto)}
.ajuda{margin:0;padding:0 12px 12px;text-align:center;font-size:11px;color:var(--cinza)}
@media (min-width:700px){
  main{padding:30px 20px 64px}
  h1{font-size:24px}
  .galeria{margin:0;gap:6px}.par-fotos{gap:6px}.soltas{margin:0;gap:6px}.legenda{margin-left:0}.solta figcaption{padding-left:0}
  .lado{padding:16px 18px}.preco{font-size:24px}
  .duas p{font-size:14px}
  .fichas{grid-template-columns:1fr 1fr;gap:28px}
  .visor{background:rgba(20,20,20,.6);align-items:center;justify-content:center}
  .visor>*{width:min(720px,92vw);background:#fff}
  .palco{flex:none;height:min(720px,70vh)}
}`;

// Visor de fotos: abre a foto tocada, troca entre as duas peças na mesma foto e aproxima com dois toques
const js = `
(function(){
  var D=${'${DADOS}'},S=D.slides,v=document.getElementById('visor');if(!v||!S.length)return;
  var g=document.getElementById('grande'),palco=document.getElementById('palco'),tr=document.getElementById('tracos');
  var bt=v.querySelectorAll('.troca button'),lado=0,n=0;
  bt[0].textContent=D.nomes[0];bt[1].textContent=D.nomes[1];
  function mostra(){
    var f=S[n].f;if(!f[lado])lado=f[0]?0:1;
    g.src=f[lado];palco.classList.remove('zoom');palco.scrollTop=0;palco.scrollLeft=0;
    for(var k=0;k<2;k++){bt[k].className=lado===k?'ativo':'';bt[k].disabled=!f[k];}
    while(tr.firstChild)tr.removeChild(tr.firstChild);
    for(var q=0;q<S.length;q++){var t=document.createElement('i');if(q===n)t.className='ativo';tr.appendChild(t);}
  }
  function fecha(){v.hidden=true;document.body.style.overflow='';}
  document.addEventListener('click',function(e){
    var f=e.target.closest('.foto[data-s]');
    if(f){n=+f.getAttribute('data-s');lado=+f.getAttribute('data-lado');v.hidden=false;document.body.style.overflow='hidden';mostra();return;}
    var t=e.target.closest('.troca button');if(t){if(!t.disabled){lado=+t.getAttribute('data-v');mostra();}return;}
    var s=e.target.closest('.seta');if(s){n=(n+ +s.getAttribute('data-d')+S.length)%S.length;mostra();return;}
    if(e.target.closest('.fechar')||e.target===v){fecha();}
  });
  var ultimo=0;
  g.addEventListener('click',function(e){
    var agora=Date.now();
    if(agora-ultimo<320){
      var r=g.getBoundingClientRect(),px=(e.clientX-r.left)/r.width,py=(e.clientY-r.top)/r.height;
      var z=palco.classList.toggle('zoom');
      if(z){palco.scrollLeft=px*g.scrollWidth-palco.clientWidth/2;palco.scrollTop=py*g.scrollHeight-palco.clientHeight/2;}
    }
    ultimo=agora;
  });
  document.addEventListener('keydown',function(e){if(e.key==='Escape')fecha();});
})();`.replace('${DADOS}', () => dados);

const html = '<!doctype html><html lang="pt-BR"><head><meta charset="utf-8">'
  + '<meta name="viewport" content="width=device-width,initial-scale=1"><meta name="robots" content="noindex">'
  + '<meta name="theme-color" content="#141414"><title>Comparação | Olden Sports</title>'
  + '<link rel="preconnect" href="https://fonts.googleapis.com"><link rel="preconnect" href="https://fonts.gstatic.com" crossorigin>'
  + '<link href="https://fonts.googleapis.com/css2?family=Montserrat:wght@400;500;600;700;800&display=swap" rel="stylesheet">'
  + '<style>' + css + '</style></head><body>'
  + '<div class="faixa">Comparação de produtos</div>'
  + '<header><img src="' + LOGO + '" alt="Olden Sports" onerror="this.outerHTML=\'<b>OLDEN SPORTS</b>\'"></header>'
  + corpo + '<footer>Olden Sports</footer><script>' + js + '</script></body></html>';
return [{ json: { html } }];
