-- =====================================================================
-- Olden Sports - 21_rls_tabelas_novas.sql
-- Fecha para a chave pública (anon/authenticated) as tabelas criadas
-- nos arquivos 14 a 18, que ficaram sem RLS:
--   whatsapp_mensagens, chamados_equipe, politicas_loja,
--   sim_conversas, sim_personas
-- e as visões do simulador (sim_resumo, sim_criterios, sim_piores,
-- sim_por_dimensao).
-- Sem RLS, quem tivesse a chave pública lia e gravava essas tabelas pela
-- API (telefones, mensagens, chamados e as políticas que a Lia usa).
-- O n8n não muda: ele usa a conexão Postgres (usuário postgres), que
-- ignora o RLS. Nenhuma política é criada: a API pública fica sem acesso.
-- Aplicado no Supabase em 30/11/2026. Pode rodar mais de uma vez.
-- =====================================================================

alter table public.whatsapp_mensagens enable row level security;
alter table public.chamados_equipe    enable row level security;
alter table public.politicas_loja     enable row level security;
alter table public.sim_conversas      enable row level security;
alter table public.sim_personas       enable row level security;

revoke all on public.sim_resumo, public.sim_criterios, public.sim_piores, public.sim_por_dimensao
  from anon, authenticated;

-- Conferência: deve voltar vazio (nenhuma tabela pública sem RLS)
select c.relname as tabela_sem_rls
from pg_class c join pg_namespace n on n.oid = c.relnamespace
where n.nspname = 'public' and c.relkind = 'r' and not c.relrowsecurity;
