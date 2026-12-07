-- Envio em fila no WhatsApp: a próxima mensagem só sai depois que a anterior foi entregue.
-- A Meta não garante a ordem de entrega de mensagens enviadas em sequência (uma mensagem com
-- fotos demora mais para ser processada e chega depois de um texto enviado em seguida).
-- O workflow 5 chama esta função depois de registrar cada envio: ela espera o recibo de entrega
-- ("delivered" ou "read") chegar em whatsapp_mensagens, até o tempo limite.
-- Devolve o status encontrado. Mensagem simulada, com erro ou inexistente não espera.
create or replace function aguardar_entrega(p_id bigint, p_segundos numeric default 8)
returns text
language plpgsql
set search_path to 'public'
as $$
declare
  v_status text;
  v_fim timestamptz := clock_timestamp() + make_interval(secs => least(greatest(coalesce(p_segundos, 8), 0), 15));
begin
  loop
    select status into v_status from whatsapp_mensagens where id = p_id;
    if v_status is null or v_status not in ('enviada', 'enviando', 'sent') then
      return coalesce(v_status, 'sem_registro');
    end if;
    if clock_timestamp() >= v_fim then
      return 'tempo_esgotado';
    end if;
    perform pg_sleep(0.25);
  end loop;
end $$;

revoke execute on function aguardar_entrega(bigint, numeric) from public;
do $$ begin
  if exists (select 1 from pg_roles where rolname = 'anon') then
    execute 'revoke execute on function aguardar_entrega(bigint, numeric) from anon, authenticated';
  end if;
end $$;
