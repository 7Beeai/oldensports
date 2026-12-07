-- Assunto de cada foto (frente, modelo, escudo, logo, gola...), para a página de comparação colocar
-- lado a lado só fotos da mesma coisa. O site só diz "frente" e "extra"; o assunto é classificado por
-- n8n/build/classificar-fotos.py e gravado como a chave "assunto" dentro de cada foto de
-- catalogo_produtos.imagens (a carga está em 33b_assunto_das_fotos_dados.sql).
-- Atenção: uma nova coleta do catálogo reescreve "imagens"; depois dela, rode a carga de novo.

-- comparar_produtos passa a devolver cada foto como {url, assunto} (antes era só o endereço)
create or replace function comparar_produtos(p_a text, p_b text)
returns jsonb language sql stable set search_path = public as $$
  select jsonb_build_object('produtos', jsonb_agg(d order by ord))
  from (
    select ord, jsonb_build_object(
      'item_group_id', p.item_group_id, 'nome', p.nome, 'imagem', p.imagens->0->>'url',
      'imagens', (select jsonb_agg(jsonb_strip_nulls(jsonb_build_object('url', i->>'url', 'assunto', i->>'assunto')))
                    from jsonb_array_elements(p.imagens) i),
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
