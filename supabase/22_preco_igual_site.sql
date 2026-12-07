-- =====================================================================
-- Olden Sports - 22_preco_igual_site.sql
-- A Lia cobra exatamente como o site (decisão do Victor, 30/11/2026):
--   Cartão = preço de venda do site (o promocional, quando houver),
--            com o parcelamento do site ("6x de R$ 5,82 sem juros").
--   Pix    = preço à vista do site (hoje, 5% sobre o preço de venda).
--   "de"   = preço cheio, só como referência quando há promoção.
-- Substitui a regra do arquivo 17 (cartão = cheio, Pix = promocional),
-- que fazia a Lia cobrar no cartão mais do que o site.
-- Os valores originais do site ficam em *_site (guardados pelo arquivo 17).
-- Depois de recarregar o catálogo do site (arquivos 11), rode:
--   update catalogo_produtos set precos_site_salvos = false;
--   update catalogo_variantes set precos_site_salvos = false;
--   select aplicar_regra_precos();
-- Pode rodar mais de uma vez.
-- =====================================================================

create or replace function aplicar_regra_precos()
returns jsonb
language plpgsql
set search_path = public
as $$
declare v_modelos int; v_tamanhos int;
begin
  -- Carga nova do site: guarda os valores do site (idempotente)
  update catalogo_produtos set preco_promocional_site = preco_promocional, preco_pix_site = preco_pix,
         parcelamento_site = parcelamento, precos_site_salvos = true
   where not precos_site_salvos;
  update catalogo_variantes set preco_promocional_site = preco_promocional, preco_pix_site = preco_pix, precos_site_salvos = true
   where not precos_site_salvos;

  -- Preços em uso = preços do site
  update catalogo_produtos set
         preco_promocional = case when coalesce(preco_promocional_site, 0) > 0 and preco_promocional_site < preco
                                  then preco_promocional_site end,
         preco_pix = preco_pix_site,
         parcelamento = replace(parcelamento_site, 'Sem juros', 'sem juros')
   where true;
  get diagnostics v_modelos = row_count;

  update catalogo_variantes set
         preco_promocional = case when coalesce(preco_promocional_site, 0) > 0 and preco_promocional_site < preco
                                  then preco_promocional_site end,
         preco_pix = preco_pix_site
   where true;
  get diagnostics v_tamanhos = row_count;

  return jsonb_build_object('modelos', v_modelos, 'tamanhos', v_tamanhos);
end $$;

select aplicar_regra_precos();

-- Conferência: deve voltar 0 (cartão e Pix iguais aos do site em todos os modelos)
select count(*) as diferentes_do_site
from catalogo_produtos
where coalesce(nullif(preco_promocional, 0), preco)
        <> case when coalesce(preco_promocional_site, 0) > 0 and preco_promocional_site < preco
                then preco_promocional_site else preco end
   or preco_pix is distinct from preco_pix_site
   or parcelamento is distinct from replace(parcelamento_site, 'Sem juros', 'sem juros');

-- Políticas que falam de preço (continuam marcadas como fictícias até a Olden confirmar)
update politicas_loja set texto = 'Formas de pagamento: cartão de crédito em até 6x sem juros, pelo mesmo preço do site, ou Pix à vista com desconto. Não há boleto. O pagamento é feito pelo link que a Lia envia, sem baixar aplicativo.'
 where tema = 'pagamento';
update politicas_loja set texto = 'Não há cupons, descontos para aposentado ou estudante, nem desconto por atraso. Os únicos descontos são as promoções que já aparecem no preço e o desconto do Pix à vista.'
 where tema = 'descontos';
