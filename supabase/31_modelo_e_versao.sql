-- Modelo e versão: liga as peças que são o mesmo produto em versões diferentes.
-- No site cada versão é um produto solto ("Uniforme 3 Jogador", "Uniforme 3 Torcedor", "Torcedora",
-- "Infantil"). Aqui o nome vira modelo (o que elas têm em comum) + versão (o acabamento ou o corte).
-- detalhes_produto passa a devolver "outras_versoes", para a Lia saber que existem, quanto custam e
-- em que tamanho têm, e comparar pelas fichas de cada uma, sem regra de produto no prompt.
alter table catalogo_produtos add column if not exists modelo text;
alter table catalogo_produtos add column if not exists versao text;

create or replace function modelo_do_produto(p_nome text)
returns text language sql immutable as $$
  select btrim(regexp_replace(regexp_replace(regexp_replace(p_nome,
      '\s+-\s+(masculin[oa]|feminin[oa]|infantil( masculino| feminino)?|unissex|juvenil|beb[eê])\s*$', '', 'i'),
      '\m(jogador|torcedora?|plus size|baby look|infantil|juvenil|feminin[oa]|masculin[oa])\M', '', 'gi'),
      '\s+', ' ', 'g'))
$$;

create or replace function versao_do_produto(p_nome text)
returns text language sql immutable as $$
  select case when p_nome ~* '\mjogador\M' then 'jogador'
              when p_nome ~* '\mtorcedora?\M' then 'torcedor'
              when p_nome ~* '\mplus size\M' then 'plus size'
              when p_nome ~* '\mbaby look\M' then 'baby look'
         end
$$;

update catalogo_produtos set modelo = modelo_do_produto(nome), versao = versao_do_produto(nome)
 where modelo is distinct from modelo_do_produto(nome) or versao is distinct from versao_do_produto(nome);

create index if not exists catalogo_produtos_modelo_idx on catalogo_produtos (departamento, lower(modelo));

-- detalhes_produto: o mesmo de antes, mais "outras_versoes" quando o modelo tem mais de uma versão
CREATE OR REPLACE FUNCTION public.detalhes_produto(p_sku text)
 RETURNS jsonb
 LANGUAGE sql
 STABLE
 SET search_path TO 'public'
AS $function$
  select jsonb_build_object(
    'item_group_id', p.item_group_id, 'nome', p.nome, 'marca', p.marca, 'clube', p.clube,
    'preco', coalesce(nullif(p.preco_promocional, 0), p.preco), 'preco_original', p.preco,
    'preco_pix', p.preco_pix, 'parcelamento', p.parcelamento,
    'descricao', p.descricao, 'medidas', p.medidas, 'atributos', atributos_produto(p.item_group_id),
    'tamanhos', (select jsonb_agg(jsonb_build_object('tamanho', v.tamanho, 'sku', v.sku,
                   'disponivel', v.disponivel and v.quantidade > 0) order by v.ordem)
                 from catalogo_variantes v where v.item_group_id = p.item_group_id),
    'fotos', jsonb_array_length(p.imagens), 'tem_video', p.video_url is not null, 'link', p.url,
    'personalizacao', texto_personalizacao(p.personalizacao))
    -- Outras versões do mesmo modelo (jogador/torcedor, masculino/feminino/infantil, plus size...): só quando existem
    || coalesce((
      select jsonb_build_object('outras_versoes', jsonb_agg(jsonb_build_object(
               'item_group_id', o.item_group_id, 'nome', o.nome, 'versao', o.versao, 'genero', o.genero,
               'preco', coalesce(nullif(o.preco_promocional, 0), o.preco), 'preco_pix', o.preco_pix,
               'tamanhos', (select jsonb_agg(v.tamanho order by v.ordem) from catalogo_variantes v
                             where v.item_group_id = o.item_group_id and v.disponivel and v.quantidade > 0)) order by o.nome))
        from catalogo_produtos o
       where o.ativo and o.item_group_id <> p.item_group_id
         and o.departamento = p.departamento and lower(o.modelo) = lower(p.modelo)
      having count(*) > 0), '{}'::jsonb)
  from catalogo_produtos p
  where p.item_group_id = coalesce((select item_group_id from catalogo_variantes where sku = upper(trim(p_sku))), upper(trim(p_sku)))
$function$;
