-- =====================================================================
-- Olden Sports - 24_personalizacao.sql
-- Personalização de nome e número, igual ao site (decisão do Victor, 30/11/2026).
-- 1. catalogo_produtos.personalizacao: o que cada peça aceita, lido da API pública
--    do site (AdditionalInfos), ex.: {"nome":{"max":13,"valor":19.90},"numero":{"max":2,"valor":19.90}}.
--    Os dados ficam em 24b_personalizacao_dados.sql.
-- 2. pedidos ganha personalizacao_nome, personalizacao_numero e valor_personalizacao.
--    O gatilho do pedido valida (a peça aceita? cabe no tamanho? número só com algarismos?)
--    e soma R$ 19,90 por campo ao valor de cada peça. Sem personalização, nada muda.
--    O valor da personalização é o mesmo no Pix e no cartão (o site não diz se o desconto
--    do Pix vale para ela; a confirmar com a Olden).
-- 3. A busca, a vitrine, os detalhes e os cartões passam a dizer se a peça é personalizável,
--    e a situação do pedido mostra a personalização.
-- Pode rodar mais de uma vez.
-- =====================================================================

alter table catalogo_produtos add column if not exists personalizacao jsonb;
alter table pedidos add column if not exists personalizacao_nome text;
alter table pedidos add column if not exists personalizacao_numero text;
alter table pedidos add column if not exists valor_personalizacao numeric not null default 0;

-- Texto curto para a Lia: "nome (até 13 caracteres) e número (até 2 algarismos), R$ 19,90 cada"
create or replace function texto_personalizacao(p jsonb)
returns text
language sql
stable
as $$
  select case when p is null or p = '{}'::jsonb then null else
    concat_ws(' e ',
      case when p ? 'nome' then 'nome (até ' || (p->'nome'->>'max') || ' caracteres)' end,
      case when p ? 'numero' then 'número (até ' || (p->'numero'->>'max') || ' algarismos)' end)
    || ', ' || case when p ? 'nome' and p ? 'numero' and (p->'nome'->>'valor') = (p->'numero'->>'valor')
                    then brl((p->'nome'->>'valor')::numeric) || ' cada'
                    else concat_ws(' + ', brl((p->'nome'->>'valor')::numeric), brl((p->'numero'->>'valor')::numeric)) end
  end
$$;

CREATE OR REPLACE FUNCTION public.trg_pedido_antes_inserir()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO 'public', 'extensions'
AS $function$
declare
  v_var  catalogo_variantes%rowtype;
  v_cat  catalogo_produtos%rowtype;
  v_prod produtos%rowtype;
  v_qtd  int;
begin
  new.sku := upper(trim(new.sku));
  new.tamanho := nullif(upper(trim(coalesce(new.tamanho, ''))), '');
  new.forma_pagamento := lower(trim(new.forma_pagamento));

  -- modelo + tamanho: acha o SKU do tamanho
  if new.sku like 'OLD-P%' then
    select v.* into v_var from catalogo_variantes v
     where v.item_group_id = new.sku
       and f_unaccent(upper(v.tamanho)) = f_unaccent(coalesce(new.tamanho, ''))
     limit 1;
    if not found then
      raise exception 'O modelo % não tem o tamanho %. Confira os tamanhos com buscar_produtos.', new.sku, coalesce(new.tamanho, '(não informado)');
    end if;
    new.sku := v_var.sku;
  end if;

  select * into v_var from catalogo_variantes where sku = new.sku for update;
  if found then
    select * into v_cat from catalogo_produtos where item_group_id = v_var.item_group_id;
    if not v_cat.ativo or not v_var.disponivel or v_var.quantidade <= 0 then
      raise exception 'O tamanho % de % está esgotado.', v_var.tamanho, v_cat.nome;
    end if;
    if v_var.quantidade < new.quantidade then
      raise exception 'Estoque insuficiente de % tamanho %: restam % unidade(s).', v_cat.nome, v_var.tamanho, v_var.quantidade;
    end if;
    new.tamanho := upper(v_var.tamanho);
    new.valor_unitario := case when new.forma_pagamento = 'pix'
                               then coalesce(v_var.preco_pix, v_cat.preco_pix, nullif(v_var.preco_promocional, 0), v_var.preco, v_cat.preco)
                               else coalesce(nullif(v_var.preco_promocional, 0), v_var.preco, nullif(v_cat.preco_promocional, 0), v_cat.preco) end;
    -- Personalização (nome e número), quando a peça permite: valida e soma ao valor de cada peça
    new.personalizacao_nome := nullif(btrim(coalesce(new.personalizacao_nome, '')), '');
    new.personalizacao_numero := nullif(regexp_replace(coalesce(new.personalizacao_numero, ''), '\s', '', 'g'), '');
    new.valor_personalizacao := 0;
    if new.personalizacao_nome is not null or new.personalizacao_numero is not null then
      if v_cat.personalizacao is null then
        raise exception '% não aceita personalização de nome e número. Registre sem personalização ou ofereça outra peça.', v_cat.nome;
      end if;
      if new.personalizacao_nome is not null then
        if v_cat.personalizacao->'nome' is null then
          raise exception '% não aceita nome personalizado.', v_cat.nome;
        end if;
        if char_length(new.personalizacao_nome) > (v_cat.personalizacao->'nome'->>'max')::int then
          raise exception 'O nome pode ter até % caracteres, contando espaços, e veio com % ("%"). Peça ao cliente um nome mais curto.',
            v_cat.personalizacao->'nome'->>'max', char_length(new.personalizacao_nome), new.personalizacao_nome;
        end if;
        new.valor_personalizacao := new.valor_personalizacao + (v_cat.personalizacao->'nome'->>'valor')::numeric;
      end if;
      if new.personalizacao_numero is not null then
        if v_cat.personalizacao->'numero' is null then
          raise exception '% não aceita número personalizado.', v_cat.nome;
        end if;
        if new.personalizacao_numero !~ '^[0-9]+$' or char_length(new.personalizacao_numero) > (v_cat.personalizacao->'numero'->>'max')::int then
          raise exception 'O número tem que ter só algarismos, até % dígitos, e veio "%".', v_cat.personalizacao->'numero'->>'max', new.personalizacao_numero;
        end if;
        new.valor_personalizacao := new.valor_personalizacao + (v_cat.personalizacao->'numero'->>'valor')::numeric;
      end if;
      new.valor_unitario := new.valor_unitario + new.valor_personalizacao;
    end if;
    new.valor_total := new.valor_unitario * new.quantidade;
    new.status := 'reservado';
    update catalogo_variantes set quantidade = quantidade - new.quantidade where sku = v_var.sku;
    return new;
  end if;

  -- demonstração antiga (8 produtos)
  select * into v_prod from produtos where sku = new.sku and ativo;
  if not found then
    raise exception 'Produto % não existe. Use o SKU que veio de buscar_produtos.', new.sku;
  end if;
  select quantidade into v_qtd from estoque where sku = new.sku and tamanho = new.tamanho for update;
  if not found then
    raise exception 'O produto % não tem o tamanho %.', new.sku, new.tamanho;
  end if;
  if v_qtd < new.quantidade then
    raise exception 'Estoque insuficiente de % tamanho %: restam % unidade(s).', new.sku, new.tamanho, v_qtd;
  end if;
  new.valor_unitario := case when new.forma_pagamento = 'pix' then v_prod.preco_pix else v_prod.preco end;
  new.valor_total := new.valor_unitario * new.quantidade;
  new.status := 'reservado';
  update estoque set quantidade = quantidade - new.quantidade where sku = new.sku and tamanho = new.tamanho;
  return new;
end $function$;

drop function if exists buscar_produtos(text, jsonb, integer);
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

drop function if exists itens_vitrine(text, integer);
CREATE OR REPLACE FUNCTION public.itens_vitrine(p_nome text, p_limite integer DEFAULT 10)
 RETURNS TABLE(item_group_id text, nome text, preco numeric, preco_de numeric, preco_pix numeric, tamanhos text[], skus text[], resumo text, imagem text, url text, personalizacao text)
 LANGUAGE sql
 STABLE
 SET search_path TO 'public'
AS $function$
  select p.item_group_id, p.nome, coalesce(nullif(p.preco_promocional, 0), p.preco),
         case when coalesce(p.preco_promocional, 0) > 0 and p.preco_promocional < p.preco then p.preco end,
         p.preco_pix, array_agg(v.tamanho order by v.ordem), array_agg(v.sku order by v.ordem),
         left(p.descricao, 200), p.imagens->0->>'url', p.url, texto_personalizacao(p.personalizacao)
  from vitrines vt
  cross join lateral unnest(vt.modelos) with ordinality as m(grupo, pos)
  join catalogo_produtos p on p.item_group_id = m.grupo and p.ativo
  join catalogo_variantes v on v.item_group_id = p.item_group_id and v.disponivel and v.quantidade > 0
  where vt.nome = p_nome and vt.ativa
  group by p.item_group_id, p.nome, p.preco, p.preco_promocional, p.preco_pix, p.descricao, p.imagens, p.url, p.personalizacao, m.pos
  order by m.pos
  limit least(greatest(coalesce(p_limite, 10), 1), 30)
$function$;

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
  from catalogo_produtos p
  where p.item_group_id = coalesce((select item_group_id from catalogo_variantes where sku = upper(trim(p_sku))), upper(trim(p_sku)))
$function$;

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
             'imagem', p.imagens->0->>'url', 'imagens', p.imagens, 'video', p.video_url, 'url', p.url,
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

CREATE OR REPLACE FUNCTION public.situacao_pedido(p_conversa uuid)
 RETURNS text
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'public'
AS $function$
declare
  v_itens text;
  v_pag   pagamentos%rowtype;
  v_etapa text;
begin
  select string_agg(p.quantidade || 'x ' || nome_produto(p.sku) || ' tam. ' || p.tamanho
                    || case when p.personalizacao_nome is not null or p.personalizacao_numero is not null
                         then ' personalizada com ' || concat_ws(' e ', 'nome "' || p.personalizacao_nome || '"', 'número ' || p.personalizacao_numero)
                         else '' end
                    || ' (' || brl(p.valor_total) || ', ' || p.forma_pagamento || ')', '; ' order by p.criado_em)
    into v_itens
    from pedidos p
   where p.conversa_id = p_conversa;

  if v_itens is null then
    return 'Nenhum pedido registrado nesta conversa.';
  end if;

  select * into v_pag from pagamentos where conversa_id = p_conversa order by criado_em desc limit 1;

  if not found then
    return 'Itens reservados: ' || v_itens || '. Link de pagamento ainda NÃO foi gerado.';
  elsif v_pag.status = 'pendente' then
    return 'Itens reservados: ' || v_itens || '. Pagamento PENDENTE (ainda não pago). Valor: ' || brl(v_pag.valor)
        || '. Link: ' || url_base() || '/webhook/olden-pagamento?t=' || v_pag.token;
  elsif v_pag.status = 'recusado' then
    return 'Itens reservados: ' || v_itens || '. O último pagamento foi RECUSADO. Ofereça gerar um novo link.';
  end if;

  select etapa into v_etapa from eventos_rastreio(v_pag.codigo_rastreio) where concluida order by quando desc limit 1;
  return 'Itens: ' || v_itens || '. Pagamento APROVADO em ' || to_char(v_pag.pago_em at time zone 'America/Sao_Paulo', 'DD/MM HH24:MI')
      || '. Código de rastreio: ' || v_pag.codigo_rastreio
      || '. Link de rastreio: ' || url_base() || '/webhook/olden-rastreio?c=' || v_pag.codigo_rastreio
      || '. Situação atual da entrega: ' || coalesce(v_etapa, 'Pagamento aprovado') || '.';
end $function$;
