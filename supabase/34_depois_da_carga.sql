-- Depois de recarregar o catálogo do site (arquivos 11_carga_catalogo_parte_N.sql), rode este arquivo.
-- A carga só inclui e atualiza o que veio na coleta; aqui o resto do catálogo é posto em dia:
--   1. sai do ar o que não veio na coleta (produto que o site tirou ou que esgotou);
--   2. preços iguais aos do site (regra do arquivo 22);
--   3. tabela de medidas, linha da camisa, modelo e versão.
-- Depois disto ainda faltam, porque dependem de dados gerados fora do banco:
--   24b_personalizacao_dados.sql (quais peças aceitam nome e número), 33b_assunto_das_fotos_dados.sql
--   (assunto das fotos) e as imagens largas do carrossel (gerar-imagens-carrossel.py).
-- Nada é apagado: o produto que sai fica com ativo = false e volta sozinho se reaparecer numa coleta.
-- Pode rodar mais de uma vez.

-- 1. Fora do ar o que não veio na última coleta (todos os produtos de uma carga têm o mesmo coletado_em)
update catalogo_produtos set ativo = false
 where ativo and coletado_em < (select max(coletado_em) from catalogo_produtos);

-- 2. Preços iguais aos do site
update catalogo_produtos set precos_site_salvos = false;
update catalogo_variantes set precos_site_salvos = false;
select aplicar_regra_precos();

-- 3. Medidas, linha, modelo e versão
select atualizar_tabela_medidas();
update catalogo_produtos set linha = linha_da_camisa(nome, marca)
 where departamento = 'camisas' and linha is distinct from linha_da_camisa(nome, marca);
update catalogo_produtos set modelo = modelo_do_produto(nome), versao = versao_do_produto(nome)
 where modelo is distinct from modelo_do_produto(nome) or versao is distinct from versao_do_produto(nome);
