#!/usr/bin/env python3
"""Gera a imagem larga (1200x628) de cada modelo para o carrossel do WhatsApp.

O cartão do carrossel é largo e o WhatsApp corta a foto quadrada do site pelo meio.
Aqui cada modelo ganha uma imagem já no formato do cartão:
a foto principal, sem a moldura branca, inteira e centralizada no fundo branco (um padrão só).

Só lê o catálogo (API de leitura do Supabase) e grava arquivos locais. Não publica nada.

Uso:
  python3 n8n/build/gerar-imagens-carrossel.py --saida PASTA               # todos os modelos ativos
  python3 n8n/build/gerar-imagens-carrossel.py --saida PASTA --amostra 20  # amostra variada + folha de conferência
  python3 n8n/build/gerar-imagens-carrossel.py --saida PASTA --nome Palmeiras  # só um clube
"""
import argparse, io, json, os, random, subprocess, sys, tempfile
from PIL import Image, ImageChops

PROJETO = 'fqxumqlfbynogzzgiwql'
TOKEN = os.path.expanduser('~/.config/olden/supabase_token')
L, A = 1200, 628
ALTURA_UTIL = 0.78  # parte da altura que aparece no cartão mais baixo (WhatsApp no computador)
ORIGEM = 'https://images.tcdn.com.br/'
# Quantos modelos de cada departamento entram na amostra de 20
COTAS = {'camisas': 10, 'bones': 3, 'calcados': 2, 'acessorios': 2, 'kits': 1, 'roupas': 1, 'equipamentos': 1}


def consultar(sql):
    r = subprocess.run(['curl', '-s', '-X', 'POST',
                        f'https://api.supabase.com/v1/projects/{PROJETO}/database/query/read-only',
                        '-H', 'Authorization: Bearer ' + open(TOKEN).read().strip(),
                        '-H', 'Content-Type: application/json', '--data', json.dumps({'query': sql})],
                       capture_output=True, check=True)
    dados = json.loads(r.stdout)
    if not isinstance(dados, list):
        sys.exit('erro na consulta: ' + json.dumps(dados)[:300])
    return dados


def baixar(url):
    if not url.startswith(ORIGEM):
        raise ValueError('foto fora do endereço esperado: ' + url)
    r = subprocess.run(['curl', '-s', '-f', '-m', '30', url], capture_output=True)
    if r.returncode != 0 or not r.stdout:
        raise ValueError('não baixou: ' + url)
    return Image.open(io.BytesIO(r.stdout)).convert('RGB')


def encaixar(img, largura, altura):
    """Reduz a foto para caber inteira na área, sem distorcer."""
    f = min(largura / img.width, altura / img.height)
    return img.resize((max(1, round(img.width * f)), max(1, round(img.height * f))), Image.LANCZOS)


def tem_fundo(img, limite=253):
    """A foto tem fundo (cinza, colorido, cenário) quando a borda não é branca."""
    w, h = img.size
    borda = [img.getpixel((x, y)) for x in range(0, w, max(1, w // 60)) for y in (2, h - 3)]
    borda += [img.getpixel((x, y)) for y in range(0, h, max(1, h // 60)) for x in (2, w - 3)]
    escuros = sum(1 for px in borda if min(px) < limite)
    return escuros > len(borda) * 0.25


def tirar_fundo(img, ferramenta):
    """Recorta a pessoa ou a peça (ferramenta tirar-fundo, Vision do macOS) e devolve sobre fundo branco.
    Se o recorte falhar ou sobrar quase nada, devolve None e a foto fica como está."""
    with tempfile.TemporaryDirectory() as d:
        ent, sai = os.path.join(d, 'e.png'), os.path.join(d, 's.png')
        img.save(ent)
        r = subprocess.run([ferramenta, ent, sai], capture_output=True)
        if r.returncode != 0 or not os.path.exists(sai):
            return None
        rec = Image.open(sai).convert('RGBA')
    alfa = rec.getchannel('A')
    cobertura = sum(alfa.histogram()[128:]) / (rec.width * rec.height)
    if cobertura < 0.05:
        return None
    branco = Image.new('RGBA', rec.size, (255, 255, 255, 255))
    return Image.alpha_composite(branco, rec).convert('RGB')


def recortar_branco(img, tolerancia=12):
    """Tira a moldura branca em volta da peça, para todas ficarem do mesmo tamanho no cartão."""
    fundo = Image.new('RGB', img.size, 'white')
    dif = ImageChops.difference(img, fundo).convert('L').point(lambda v: 255 if v > tolerancia else 0)
    caixa = dif.getbbox()
    return img.crop(caixa) if caixa else img


def montar(foto):
    """Um padrão só: a foto principal, sem moldura, inteira e centralizada no fundo branco.
    O cartão do WhatsApp mostra uma faixa mais baixa que a imagem (corta em cima e embaixo),
    então a peça ocupa no máximo ALTURA_UTIL da altura."""
    tela = Image.new('RGB', (L, A), 'white')
    p = encaixar(recortar_branco(foto), round(L * 0.90), round(A * ALTURA_UTIL))
    tela.paste(p, ((L - p.width) // 2, (A - p.height) // 2))
    return tela


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument('--saida', required=True)
    ap.add_argument('--amostra', type=int, default=0)
    ap.add_argument('--tirar-fundo', dest='tirar_fundo', default='', help='caminho do binário tirar-fundo (compile n8n/build/tirar-fundo.swift); fotos com fundo são recortadas')
    ap.add_argument('--pular-existentes', dest='pular_existentes', action='store_true', help='não refaz o que já está na pasta de saída')
    ap.add_argument('--so-sem-imagem', dest='so_sem_imagem', action='store_true', help='só os modelos que ainda não têm imagem larga no catálogo (novos ou com foto trocada)')
    ap.add_argument('--folha', action='store_true', help='gera também a folha de conferência')
    ap.add_argument('--nome', default='', help='só modelos cujo nome ou clube contém este texto (ex.: Palmeiras)')
    a = ap.parse_args()
    os.makedirs(a.saida, exist_ok=True)

    modelos = consultar("select item_group_id, nome, clube, departamento, imagens from catalogo_produtos "
                        "where ativo and jsonb_array_length(imagens) > 0 "
                        + ("and imagem_carrossel is null " if a.so_sem_imagem else "") + "order by item_group_id")
    if a.nome:
        alvo = a.nome.lower()
        modelos = [m for m in modelos if alvo in (m['nome'] or '').lower() or alvo in (m.get('clube') or '').lower()]
    if a.amostra:
        random.seed(7)
        escolhidos = []
        for dep, n in COTAS.items():
            grupo = [m for m in modelos if m['departamento'] == dep]
            escolhidos += random.sample(grupo, min(n, len(grupo)))
        modelos = escolhidos[:a.amostra]

    feitos, falhas = [], []
    for m in modelos:
        if a.pular_existentes and os.path.exists(os.path.join(a.saida, m['item_group_id'] + '.jpg')):
            continue
        try:
            urls = [i['url'] for i in m['imagens'] if i.get('url')][:1]
            foto, obs = baixar(urls[0]), ''
            if a.tirar_fundo and tem_fundo(foto):
                sem = tirar_fundo(foto, a.tirar_fundo)
                foto, obs = (sem, ' [fundo removido]') if sem else (foto, ' [COM FUNDO: recorte falhou]')
            img = montar(foto)
            caminho = os.path.join(a.saida, m['item_group_id'] + '.jpg')
            img.save(caminho, quality=86, optimize=True)
            feitos.append((m, img))
            print('ok   ', m['item_group_id'], m['nome'] + obs)
        except Exception as e:  # um modelo com problema não derruba os outros
            falhas.append(m['item_group_id'])
            print('FALHA', m['item_group_id'], e)

    if (a.amostra or a.folha) and feitos:
        # Folha de conferência: todas as imagens da amostra numa grade, para olhar de uma vez
        col, lw, la = 4, 600, 314
        lin = (min(len(feitos), 40) + col - 1) // col
        folha = Image.new('RGB', (col * lw + (col + 1) * 12, lin * la + (lin + 1) * 12), (60, 60, 60))
        for i, (_, img) in enumerate(feitos[:40]):
            folha.paste(img.resize((lw, la), Image.LANCZOS), (12 + (i % col) * (lw + 12), 12 + (i // col) * (la + 12)))
        folha.save(os.path.join(a.saida, '_folha-de-conferencia.jpg'), quality=85)

    print(f'\n{len(feitos)} gerada(s), {len(falhas)} falha(s)', falhas or '')


if __name__ == '__main__':
    main()
