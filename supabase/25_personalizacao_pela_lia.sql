-- =====================================================================
-- Olden Sports - 25_personalizacao_pela_lia.sql
-- A Lia passa a fechar pedido personalizado (nome e número), depois do
-- arquivo 24 (banco) e do prompt v15. Decisão do Victor, 30/11/2026.
-- Pode rodar mais de uma vez.
-- =====================================================================

update politicas_loja set texto = 'Quando a camisa permite, dá para personalizar nome e número (R$ 19,90 cada, o mesmo valor no cartão e no Pix). A personalização não aumenta o prazo de envio. Produto personalizado não pode ser trocado nem devolvido, a não ser por defeito de fabricação ou erro na personalização feita pela Olden. Por aqui você fecha o pedido personalizado seguindo "Personalização".'
 where tema = 'personalizacao';

select tema, texto from politicas_loja where tema = 'personalizacao';
