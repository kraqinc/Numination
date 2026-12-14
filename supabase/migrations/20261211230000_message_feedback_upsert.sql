create or replace function public.upsert_message_feedback(
  p_user_id uuid,
  p_message_id text,
  p_chat_id text,
  p_kind text,
  p_note text default null
)
returns table (id uuid, kind text, "createdAt" timestamptz, inserted boolean)
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_existing_id uuid;
  v_id uuid;
  v_created_at timestamptz;
  v_inserted boolean := false;
begin
  if p_user_id is null or p_message_id is null or pg_catalog.length(p_message_id) < 1
     or p_chat_id is null or p_kind not in ('positive', 'negative')
     or (p_note is not null and pg_catalog.length(p_note) > 2000) then
    raise exception 'INVALID_MESSAGE_FEEDBACK';
  end if;
  perform pg_catalog.pg_advisory_xact_lock(
    pg_catalog.hashtextextended(p_user_id::text || ':' || p_message_id, 0)
  );
  select f.id into v_existing_id
    from public."MessageFeedback" as f
   where f."userId" = p_user_id and f."messageId" = p_message_id
   order by f."createdAt" desc limit 1 for update;
  if v_existing_id is not null then
    update public."MessageFeedback"
       set kind = p_kind, note = p_note, "chatId" = p_chat_id
     where id = v_existing_id
     returning id, "createdAt" into v_id, v_created_at;
  else
    insert into public."MessageFeedback" ("userId", "messageId", "chatId", kind, note)
    values (p_user_id, p_message_id, p_chat_id, p_kind, p_note)
    returning id, "createdAt" into v_id, v_created_at;
    v_inserted := true;
  end if;
  return query select v_id, p_kind, v_created_at, v_inserted;
end;
$$;
revoke all on function public.upsert_message_feedback(uuid, text, text, text, text) from public, anon, authenticated;
grant execute on function public.upsert_message_feedback(uuid, text, text, text, text) to service_role;
