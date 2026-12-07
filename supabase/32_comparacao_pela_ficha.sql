-- Comparação lado a lado: atributos tirados da lista de detalhes da ficha, não de frases soltas.
-- Antes, quando a ficha não tinha "Escudo: ...", o atributo vinha da primeira frase que citava a palavra
-- (ex.: "Escudo: Inspirado no tradicional azul italiano..."), o que saía errado no cartão e na página.
-- Agora a ordem é: 1º linha "Palavra: valor"; 2º item da lista que começa pela palavra; 3º item da lista
-- que cita a palavra; 4º frase solta, só quando a ficha não tem lista nenhuma.
create or replace function atributo_da_descricao(p_descricao text, p_palavras text, p_so_linha boolean default false)
returns text language sql immutable set search_path = public as $$
  select coalesce(
    (select trim(m[1]) from regexp_matches(p_descricao, '(?in)^\s*[-•*]?\s*((?:' || p_palavras || ')[^:\n]{0,20}:\s*[^\n]{1,120})') as m limit 1),
    (select trim(m[1]) from regexp_matches(p_descricao, '(?in)^\s*[-•*]\s*((?:' || p_palavras || ')\M[^\n]{1,120})') as m limit 1),
    (select trim(m[1]) from regexp_matches(p_descricao, '(?in)^\s*[-•*]\s*([^\n]{0,80}(?:' || p_palavras || ')[^\n]{0,80})') as m limit 1),
    case when p_so_linha or p_descricao ~ '(?n)^\s*[-•*]\s' then null else
      (select left(trim(m[1]), 140) from regexp_matches(p_descricao, '(?i)([^.\n]*\y(?:' || p_palavras || ')\y[^.\n]*)') as m limit 1) end)
$$;

create or replace function atributos_produto(p_grupo text)
returns jsonb language sql stable set search_path = public as $$
  select jsonb_strip_nulls(jsonb_build_object(
    'material', coalesce(atributo_da_descricao(p.descricao, 'composi[cç][aã]o|material'),
                         atributo_da_descricao(p.descricao, 'tecido')),
    'gola',     atributo_da_descricao(p.descricao, 'gola'),
    'escudo',   atributo_da_descricao(p.descricao, 'escudo|emblema'),
    'manga',    atributo_da_descricao(p.descricao, 'manga', true)))
  from catalogo_produtos p where p.item_group_id = p_grupo
$$;

-- comparar_produtos devolve também todas as fotos, a lista de detalhes da ficha, as medidas e a versão de cada peça
create or replace function comparar_produtos(p_a text, p_b text)
returns jsonb language sql stable set search_path = public as $$
  select jsonb_build_object('produtos', jsonb_agg(d order by ord))
  from (
    select ord, jsonb_build_object(
      'item_group_id', p.item_group_id, 'nome', p.nome, 'imagem', p.imagens->0->>'url',
      'imagens', (select jsonb_agg(i->>'url') from jsonb_array_elements(p.imagens) i),
      'preco', coalesce(nullif(p.preco_promocional, 0), p.preco), 'preco_original', p.preco, 'preco_pix', p.preco_pix,
      'parcelamento', p.parcelamento, 'versao', p.versao, 'modelo', p.modelo, 'link', p.url, 'medidas', p.medidas,
      'tamanhos', (select jsonb_agg(v.tamanho order by v.ordem) from catalogo_variantes v
                    where v.item_group_id = p.item_group_id and v.disponivel and v.quantidade > 0),
      'atributos', atributos_produto(p.item_group_id),
      'detalhes', (select jsonb_agg(t.item order by t.n)
                     from (select trim(m[1]) as item, row_number() over () as n
                             from regexp_matches(p.descricao, '(?n)^\s*[-•*]\s*([^\n]{3,160})', 'g') as m limit 18) t)) as d
    from (values (1, p_a), (2, p_b)) as x(ord, sku)
    join catalogo_produtos p on p.item_group_id = coalesce((select item_group_id from catalogo_variantes where sku = upper(trim(x.sku))), upper(trim(x.sku)))
  ) s
$$;
