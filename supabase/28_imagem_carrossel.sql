-- Imagem larga (1200x628) de cada modelo para o carrossel do WhatsApp.
-- O cartão do carrossel é largo e o WhatsApp corta a foto quadrada do site. As imagens largas são geradas
-- por n8n/build/gerar-imagens-carrossel.py e ficam no bucket público "carrossel" do Storage.
-- Modelo sem imagem larga (coluna vazia) continua usando a foto do site.
alter table catalogo_produtos add column if not exists imagem_carrossel text;

-- produtos_para_blocos passa a devolver também "imagem_carrossel" (o resto é igual)
CREATE OR REPLACE FUNCTION public.produtos_para_blocos(p_skus jsonb)
 RETURNS jsonb
 LANGUAGE sql
 STABLE
 SET search_path TO 'public'
AS $function$
  select coalesce(jsonb_object_agg(x.chave, x.dados), '{}'::jsonb)
  from (
    select s.chave, jsonb_build_object(
             'item_group_id', p.item_group_id, 'nome', p.nome,
             'preco', coalesce(nullif(p.preco_promocional, 0), p.preco), 'preco_original', p.preco,
             'preco_pix', p.preco_pix, 'parcelamento', p.parcelamento,
             'imagem', p.imagens->0->>'url', 'imagem_carrossel', p.imagem_carrossel, 'imagens', p.imagens, 'video', p.video_url, 'url', p.url,
             'departamento', p.departamento, 'faixa_etaria', p.faixa_etaria, 'genero', p.genero,
             'atributos', atributos_produto(p.item_group_id),
             'tamanho', v.tamanho,
             'tamanhos', (select jsonb_agg(v2.tamanho order by v2.ordem) from catalogo_variantes v2
                           where v2.item_group_id = p.item_group_id and v2.disponivel and v2.quantidade > 0),
             'skus', (select jsonb_agg(v2.sku order by v2.ordem) from catalogo_variantes v2
                       where v2.item_group_id = p.item_group_id and v2.disponivel and v2.quantidade > 0),
             'disponivel', case when v.sku is not null then v.disponivel and v.quantidade > 0
                                else exists (select 1 from catalogo_variantes v3 where v3.item_group_id = p.item_group_id
                                              and v3.disponivel and v3.quantidade > 0) end and p.ativo,
             'resumo', left(p.descricao, 160),
             'personalizacao', texto_personalizacao(p.personalizacao)) as dados
    from (select distinct upper(trim(value)) as chave from jsonb_array_elements_text(coalesce(p_skus, '[]'::jsonb))) s
    left join catalogo_variantes v on v.sku = s.chave
    join catalogo_produtos p on p.item_group_id = coalesce(v.item_group_id, s.chave)
  ) x
$function$;
