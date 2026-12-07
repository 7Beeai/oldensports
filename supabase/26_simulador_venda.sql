-- =====================================================================
-- Olden Sports - 26_simulador_venda.sql
-- Venda vira a métrica principal do simulador (bloco 1 da otimização,
-- 03/12/2026). Cada conversa guarda o modelo que fez a Lia, e o resumo
-- da rodada mostra quantos clientes com intenção de compra fecharam e
-- pagaram.
--   com_intencao_de_compra: persona que quer comprar para si, de presente
--                           ou tirar dúvida de tamanho antes de comprar
--   pedidos_registrados:    conversas com pedido no banco
--   vendas_pagas:           conversas com pagamento aprovado (o cliente pagou o link)
--   taxa_de_venda_pct:      vendas pagas entre quem tinha intenção de compra
-- Pode rodar mais de uma vez.
-- =====================================================================

alter table sim_conversas add column if not exists modelo_lia text;

create or replace view sim_resumo as
select c.rodada,
       count(*)                                              as conversas,
       count(*) filter (where c.aprovado)                    as aprovadas,
       round(avg(c.nota_geral), 1)                           as nota_media,
       round(avg(c.turnos), 1)                               as turnos_medios,
       count(*) filter (where c.desfecho = 'comprou')        as compraram,
       count(*) filter (where c.desfecho = 'desistiu')       as desistiram,
       count(*) filter (where c.desfecho = 'humano')         as pediram_humano,
       count(*) filter (where c.desfecho = 'limite_de_turnos') as sem_desfecho,
       min(c.criado_em)                                      as inicio,
       (select count(*) from sim_personas p where p.rodada = c.rodada) as personas,
       string_agg(distinct c.modelo_lia, ', ')               as modelo_lia,
       count(*) filter (where p.combinacao->>'intencao' in
         ('comprar para si', 'comprar de presente para outra pessoa', 'tirar dúvida de tamanho antes de comprar')) as com_intencao_de_compra,
       count(*) filter (where jsonb_array_length(coalesce(c.fatos->'pedidos', '[]')) > 0) as pedidos_registrados,
       count(*) filter (where exists (select 1 from jsonb_array_elements(coalesce(c.fatos->'pagamentos', '[]')) x
                                      where x->>'status' = 'pago')) as vendas_pagas,
       round(100.0 * count(*) filter (where p.combinacao->>'intencao' in
               ('comprar para si', 'comprar de presente para outra pessoa', 'tirar dúvida de tamanho antes de comprar')
             and exists (select 1 from jsonb_array_elements(coalesce(c.fatos->'pagamentos', '[]')) x where x->>'status' = 'pago'))
         / nullif(count(*) filter (where p.combinacao->>'intencao' in
               ('comprar para si', 'comprar de presente para outra pessoa', 'tirar dúvida de tamanho antes de comprar')), 0)) as taxa_de_venda_pct
from sim_conversas c
left join sim_personas p on p.id = c.persona_id
group by c.rodada;

-- Conferência: as 4 últimas rodadas com as colunas novas
select rodada, conversas, aprovadas, nota_media, modelo_lia, com_intencao_de_compra, pedidos_registrados, vendas_pagas, taxa_de_venda_pct
from sim_resumo order by inicio desc limit 4;
