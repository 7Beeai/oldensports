-- =====================================================================
-- Olden Sports - 23_politicas_do_site.sql
-- Troca as políticas inventadas pelo que o site da Olden publica
-- (oldensports.com.br: rodapé, Trocas e Devoluções, Dúvidas Frequentes,
-- faixa do topo), lido em 30/11/2026. Decisão do Victor, 30/11/2026.
-- ficticio = false: veio do site. ficticio = true: o site não publica
-- (ex.: dias de entrega por região), então segue como estimativa nossa.
-- A Olden ainda vai confirmar tudo; quando confirmar, só trocar o texto.
-- Pode rodar mais de uma vez.
-- =====================================================================

insert into politicas_loja (tema, ordem, texto, ficticio) values
('empresa', 1, 'A Olden Sports é a FSAB Artigos Esportivos Ltda ME, CNPJ 22.302.612/0001-71, com central em Cerquilho (SP). Vende pelo site oldensports.com.br e tem lojas físicas em quatro shoppings de SP: Shopping Piracicaba (Av. Limeira, 722, Piracicaba), Shopping Dom Pedro (Av. Guilherme Campos, 500, Campinas), Shopping Ribeirão (Av. Cel. Fernando Ferreira Leite, 1540, Ribeirão Preto) e Shopping Iguatemi Sorocaba (Av. Gisele Constantino, 1850, Votorantim). E-mail do SAC: sac@oldensports.com.br.', false),
('atendimento_humano', 2, 'A equipe atende de segunda a sexta, das 8h às 18h (horário de Brasília). Fora desse horário, responde no próximo dia útil.', false),
('frete', 3, 'Frete grátis em compras acima de R$ 149,90 para as regiões Sul e Sudeste, Bahia e Distrito Federal. Nos outros casos o frete depende do CEP e da forma de envio, e você ainda não consegue calcular esse valor por aqui: diga isso com naturalidade e que no site o valor aparece ao informar o CEP na página do produto. Entrega para todo o Brasil.', false),
('prazo', 4, 'Pedido aprovado até as 10h de um dia útil é enviado no mesmo dia; depois das 10h, em até 1 dia útil; no fim de semana ou feriado, no próximo dia útil. A personalização não aumenta o prazo. O tempo de entrega depende do CEP e da forma de envio, em dias úteis: use a ferramenta prazo_entrega, que dá uma estimativa, nunca uma garantia.', true),
('pagamento', 5, 'A loja aceita Pix, cartão de crédito em até 6x sem juros e boleto. Os preços são os mesmos do site, e o Pix à vista tem desconto. Por aqui você fecha no Pix ou no cartão, pelo link que envia; boleto só pelo site.', false),
('descontos', 6, 'Os descontos são as promoções que já aparecem no preço e o desconto do Pix à vista. No site, quem cadastra o e-mail para receber novidades ganha um cupom de 10% na primeira compra; por aqui você não aplica cupom. Não há desconto para aposentado ou estudante, nem desconto por atraso.', false),
('originalidade', 7, 'Todos os produtos são 100% originais e licenciados, comprados de fabricantes, distribuidores e fornecedores oficiais, com as etiquetas de autenticidade do fabricante. Todo pedido vai com nota fiscal.', false),
('personalizacao', 8, 'Quando a camisa permite, dá para personalizar nome e número (R$ 19,90 cada). A personalização não aumenta o prazo de envio. Produto personalizado não pode ser trocado nem devolvido, a não ser por defeito de fabricação ou erro na personalização feita pela Olden. Por aqui você ainda não fecha pedido personalizado: quem quiser personalizar compra pelo site, na página da camisa.', false),
('troca', 9, 'Troca e devolução em até 30 dias depois do recebimento, pelo site app.trocame.com/oldensports, com o número do pedido e o e-mail da compra. A peça precisa estar sem uso, sem lavagem, na embalagem original e com a etiqueta. O frete da troca até a loja é pago pela Olden (código de postagem dos Correios, PAC, enviado por e-mail). Na troca, a Olden manda um vale-troca do valor pago, e o reenvio da primeira troca tem frete grátis. Na devolução, o reembolso sai na mesma forma de pagamento (no cartão, o estorno pode levar até 60 dias para aparecer na fatura; no Pix e no boleto, na conta do mesmo CPF), em até 7 dias depois que a peça chega. Produto personalizado não troca nem devolve, salvo defeito ou erro na personalização. Pergunta sobre troca antes de comprar (ex.: "e se não servir?") é dúvida de pré-venda: responda você mesma com estas regras, sem chamar a equipe. Só se o cliente já comprou e quer trocar ou devolver essa compra, mande o link e passe o caso para a equipe.', false),
('rastreio', 10, 'O rastreio é enviado assim que a nota fiscal é emitida, e as movimentações aparecem depois que o pacote entra na transportadora.', false),
('reserva', 11, 'Não existe reserva de peça sem pedido. Quando o cliente confirma o pedido, a peça fica separada no estoque enquanto o pagamento está pendente.', true)
on conflict (tema) do update set ordem = excluded.ordem, texto = excluded.texto, ficticio = excluded.ficticio;

-- Horário da equipe igual ao do site: segunda a sexta, das 8h às 18h
create or replace function situacao_equipe_agora()
returns text
language plpgsql
stable
as $$
declare
  agora timestamp := now() at time zone 'America/Sao_Paulo';
  d date := agora::date;
  h numeric := extract(hour from agora) + extract(minute from agora) / 60;
  dow int := extract(isodow from agora);
  prox date;
begin
  if dow between 1 and 5 and h >= 8 and h < 18 then
    return 'a equipe está atendendo agora (até as 18h).';
  end if;
  prox := case when dow between 1 and 5 and h < 8 then d else d + 1 end;
  while extract(isodow from prox) in (6, 7) loop prox := prox + 1; end loop;
  return 'a equipe está fora do horário agora; volta ' ||
         case when prox = d then 'hoje (' || dia_semana_pt(prox) || ', ' || to_char(prox, 'DD/MM') || ')'
              when prox = d + 1 then 'amanhã (' || dia_semana_pt(prox) || ', ' || to_char(prox, 'DD/MM') || ')'
              else 'na ' || dia_semana_pt(prox) || ', ' || to_char(prox, 'DD/MM') end || ', às 8h.';
end $$;

-- Prazo: postagem pela regra do site (até as 10h de dia útil sai no mesmo dia; senão, no próximo dia útil).
-- Os dias de transporte por região são estimativa nossa: o site não publica.
create or replace function prazo_entrega(p_uf text)
returns text
language plpgsql
stable
as $$
declare
  uf text := upper(trim(coalesce(p_uf, '')));
  regiao text; minimo int; maximo int;
  agora timestamp := now() at time zone 'America/Sao_Paulo';
  hoje date := agora::date;
  postagem date; de date; ate date;
begin
  regiao := case
    when uf in ('SP','RJ','MG','ES') then 'Sudeste'
    when uf in ('PR','SC','RS') then 'Sul'
    when uf in ('DF','GO','MT','MS') then 'Centro-Oeste'
    when uf in ('BA','SE','AL','PE','PB','RN','CE','PI','MA') then 'Nordeste'
    when uf in ('AM','PA','AC','RO','RR','AP','TO') then 'Norte'
  end;
  if regiao is null then
    return 'UF não reconhecida. Pergunte ao cliente o estado (ex.: MG, SP) e chame de novo.';
  end if;
  select case regiao when 'Sudeste' then 2 when 'Sul' then 3 when 'Norte' then 7 else 5 end,
         case regiao when 'Sudeste' then 6 when 'Sul' then 8 when 'Norte' then 14 else 10 end
    into minimo, maximo;
  postagem := case when extract(isodow from hoje) between 1 and 5 and extract(hour from agora) < 10
                   then hoje else somar_dias_uteis(hoje, 1) end;
  de := somar_dias_uteis(postagem, minimo);
  ate := somar_dias_uteis(postagem, maximo);
  return 'Região ' || regiao || '. Se o pagamento for aprovado agora (' || dia_semana_pt(hoje) || ', ' || to_char(agora, 'DD/MM "às" HH24:MI') ||
         '), o pedido é enviado ' || case when postagem = hoje then 'hoje' else dia_semana_pt(postagem) || ', ' || to_char(postagem, 'DD/MM') end ||
         ', e a entrega estimada fica entre ' || to_char(de, 'DD/MM') || ' e ' || to_char(ate, 'DD/MM') ||
         ' (' || dia_semana_pt(ate) || '). É uma estimativa em dias úteis, sem feriados, e depende do CEP e da forma de envio: não é garantia. ' ||
         'Compare com a data que o cliente precisa e diga com clareza se a data dele fica antes, dentro ou depois dessa janela.';
end $$;

-- Conferência
select tema, ficticio, left(texto, 70) as texto from politicas_loja order by ordem;
