-- Linha da camisa: de jogo, retrô, polo, treino ou casual.
-- O site não classifica as camisas, e a busca por texto não distingue "camisa de jogo" de camisa casual
-- do clube. A linha é deduzida do nome e da marca e vira um filtro de buscar_produtos.
--   jogo   = uniforme oficial da temporada (nome com "Uniforme", "Jogador", "Torcedor(a)")
--   retro  = reedição de camisa antiga
--   polo   = camisa polo
--   treino = treino, viagem, concentração, aquecimento
--   casual = licenciada para o dia a dia
alter table catalogo_produtos add column if not exists linha text;

create or replace function linha_da_camisa(p_nome text, p_marca text)
returns text
language sql
immutable
as $$
  select case
    when p_nome ~* 'treino|aquecimento|pr[eé][- ]jogo|viagem|concentra' then 'treino'
    when p_nome ~* 'retr[oô]' or p_marca in ('Retrômania', 'Liga Retro') then 'retro'
    when p_nome ~* 'uniforme|\mjogador\M|\mtorcedor(a)?\M|\mjogo [123]\M' then 'jogo'
    when p_nome ~* '\mpolo\M' then 'polo'
    else 'casual'
  end
$$;

update catalogo_produtos set linha = linha_da_camisa(nome, marca)
 where departamento = 'camisas' and linha is distinct from linha_da_camisa(nome, marca);

-- buscar_produtos aceita o filtro "linha" (o resto é igual)
CREATE OR REPLACE FUNCTION public.buscar_produtos(consulta text DEFAULT ''::text, filtros jsonb DEFAULT '{}'::jsonb, limite integer DEFAULT 5)
 RETURNS TABLE(item_group_id text, nome text, preco numeric, preco_de numeric, preco_pix numeric, tamanhos text[], skus text[], resumo text, imagem text, url text, relevancia real, personalizacao text)
 LANGUAGE sql
 STABLE
 SET search_path TO 'public', 'extensions'
AS $function$
  with q as (
    select nullif(trim(coalesce(consulta, '')), '') as texto,
           case when nullif(trim(coalesce(consulta, '')), '') is null then null
                else nullif(replace(plainto_tsquery('portuguese', f_unaccent(consulta))::text, ' & ', ' | '), '')::tsquery
           end as tsq
  ),
  candidatos as (
    select p.*,
           case when q.texto is null then 0
                else coalesce(ts_rank(p.busca, q.tsq), 0)
                     + similarity(f_unaccent(lower(p.nome)), f_unaccent(lower(q.texto)))
           end as rel
    from catalogo_produtos p, q
    where p.ativo
      and (filtros->>'departamento' is null or p.departamento = filtros->>'departamento')
      and (filtros->>'categoria'    is null or f_unaccent(lower(p.categoria)) = f_unaccent(lower(filtros->>'categoria')))
      and (filtros->>'clube'        is null or f_unaccent(lower(p.clube))     = f_unaccent(lower(filtros->>'clube')))
      and (filtros->>'genero'       is null or p.genero = filtros->>'genero')
      and (filtros->>'faixa_etaria' is null or p.faixa_etaria = filtros->>'faixa_etaria')
      and (filtros->>'linha'        is null or p.linha = lower(filtros->>'linha'))
      and (filtros->>'preco_max'    is null or coalesce(p.preco_pix, p.preco) <= (filtros->>'preco_max')::numeric)
      and (q.texto is null
           or (q.tsq is not null and p.busca @@ q.tsq)
           or similarity(f_unaccent(lower(p.nome)), f_unaccent(lower(q.texto))) > 0.2)
  )
  select c.item_group_id, c.nome, coalesce(nullif(c.preco_promocional, 0), c.preco),
         case when coalesce(c.preco_promocional, 0) > 0 and c.preco_promocional < c.preco then c.preco end,
         c.preco_pix, array_agg(v.tamanho order by v.ordem), array_agg(v.sku order by v.ordem),
         left(c.descricao, 200), c.imagens->0->>'url', c.url, c.rel::real, texto_personalizacao(c.personalizacao)
  from candidatos c
  join catalogo_variantes v on v.item_group_id = c.item_group_id and v.disponivel and v.quantidade > 0
  where (filtros->>'tamanho' is null
         or exists (select 1 from catalogo_variantes v2
                     where v2.item_group_id = c.item_group_id and v2.disponivel and v2.quantidade > 0
                       and upper(v2.tamanho) = upper(filtros->>'tamanho')))
  group by c.item_group_id, c.nome, c.preco, c.preco_promocional, c.preco_pix, c.descricao, c.imagens, c.url, c.rel, c.destaque, c.lancamento, c.personalizacao
  order by c.rel desc, c.destaque desc, c.lancamento desc, c.nome
  limit least(greatest(coalesce(limite, 5), 1), 10)
$function$;
