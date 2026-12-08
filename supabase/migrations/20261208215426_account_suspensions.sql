-- Account suspensions are administered by trusted server code only.
alter table public.user_moderation
  add column if not exists suspension_started_at timestamptz,
  add column if not exists suspension_duration_seconds bigint,
  add column if not exists suspension_permanent boolean not null default false;

update public.user_moderation
set suspension_started_at = coalesce(suspension_started_at, created_at, now()),
    suspension_permanent = case when banned and suspended_until is null then true else suspension_permanent end,
    suspension_duration_seconds = case
      when banned and suspended_until is not null and suspension_started_at is null
        then greatest(0, floor(extract(epoch from (suspended_until - coalesce(created_at, now()))))::bigint)
      else suspension_duration_seconds
    end
where banned = true;

revoke all on table public.user_moderation from anon, authenticated;

create or replace function public.prevent_client_suspension_edits()
returns trigger
language plpgsql
set search_path = pg_catalog, public
as $$
begin
  if auth.uid() is not null and (
    new.banned is distinct from old.banned or
    new.suspended_until is distinct from old.suspended_until
  ) then
    raise exception 'Account suspension state is server managed';
  end if;
  return new;
end;
$$;
revoke all on function public.prevent_client_suspension_edits() from public, anon, authenticated;

drop trigger if exists prevent_client_suspension_edits on public.profiles;
create trigger prevent_client_suspension_edits
before update of banned, suspended_until on public.profiles
for each row execute function public.prevent_client_suspension_edits();
