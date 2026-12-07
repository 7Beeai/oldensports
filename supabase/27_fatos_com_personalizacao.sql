-- =====================================================================
-- Olden Sports - 27_fatos_com_personalizacao.sql
-- O simulador e a bateria mostram à avaliadora o que ficou no banco
-- (fatos_sessao). O pedido passa a mostrar a personalização (nome,
-- número e valor); sem isso a avaliadora achava que o nome confirmado
-- não tinha sido registrado. 03/12/2026. Pode rodar mais de uma vez.
-- =====================================================================

CREATE OR REPLACE FUNCTION public.fatos_sessao(p_sessao text)
 RETURNS jsonb
 LANGUAGE sql
 STABLE
 SET search_path TO 'public'
AS $function$
  with cv as (
    select c.* from conversas c
    join clientes cl on cl.id = c.cliente_id
    where cl.identificador = p_sessao
  )
  select jsonb_build_object(
    'interesses', coalesce((select jsonb_agg(distinct nome_produto(i.sku)) from interesses i where i.conversa_id in (select id from cv)), '[]'::jsonb),
    'interesses_sku', coalesce((select jsonb_agg(distinct i.sku) from interesses i where i.conversa_id in (select id from cv)), '[]'::jsonb),
    'pedidos', coalesce((select jsonb_agg(jsonb_build_object(
        'sku', p.sku, 'produto', nome_produto(p.sku), 'tamanho', p.tamanho, 'quantidade', p.quantidade,
        'forma_pagamento', p.forma_pagamento, 'nome_cliente', p.nome_cliente,
        'personalizacao_nome', p.personalizacao_nome, 'personalizacao_numero', p.personalizacao_numero,
        'valor_personalizacao', p.valor_personalizacao,
        'valor_total', p.valor_total, 'status', p.status) order by p.criado_em)
      from pedidos p where p.conversa_id in (select id from cv)), '[]'::jsonb),
    'pagamentos', coalesce((select jsonb_agg(jsonb_build_object(
        'status', pg.status, 'valor', pg.valor, 'codigo_rastreio', pg.codigo_rastreio) order by pg.criado_em)
      from pagamentos pg where pg.conversa_id in (select id from cv)), '[]'::jsonb),
    'avaliacoes', coalesce((select jsonb_agg(jsonb_build_object('nota', a.nota, 'comentario', a.comentario))
      from avaliacoes a where a.conversa_id in (select id from cv)), '[]'::jsonb),
    'chamados_equipe', coalesce((select jsonb_agg(jsonb_build_object('motivo', ch.motivo, 'resumo', ch.resumo, 'referencia', ch.referencia) order by ch.id)
      from chamados_equipe ch where ch.conversa_id in (select id from cv)), '[]'::jsonb),
    'status_final', (select status from cv order by iniciada_em desc limit 1)
  )
$function$;
