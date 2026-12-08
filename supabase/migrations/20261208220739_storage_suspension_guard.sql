-- Direct Storage API requests must honor the same server-managed suspension
-- state as Edge Function routes. This helper can only inspect auth.uid().
create or replace function private.current_user_has_active_suspension()
returns boolean
language sql
stable
security definer
set search_path = pg_catalog, public, private
as $$
  select
    exists (
      select 1
      from public.user_moderation moderation
      where moderation.user_id = auth.uid()
        and moderation.banned = true
        and (
          moderation.suspension_permanent = true
          or moderation.suspended_until is null
          or moderation.suspended_until > now()
        )
    )
    or exists (
      select 1
      from public.profiles profile
      where profile.id = auth.uid()
        and profile.banned = true
        and (profile.suspended_until is null or profile.suspended_until > now())
    );
$$;
revoke all on function private.current_user_has_active_suspension() from public, anon;
grant usage on schema private to authenticated;
grant execute on function private.current_user_has_active_suspension() to authenticated;

drop policy if exists artifacts_bucket_all_own on storage.objects;
create policy artifacts_bucket_all_own
on storage.objects for all to authenticated
using (
  bucket_id = 'artifacts'
  and (storage.foldername(name))[1] = (select auth.uid())::text
  and not (select private.current_user_has_active_suspension())
)
with check (
  bucket_id = 'artifacts'
  and (storage.foldername(name))[1] = (select auth.uid())::text
  and not (select private.current_user_has_active_suspension())
);

drop policy if exists avatars_write_own on storage.objects;
create policy avatars_write_own
on storage.objects for insert to authenticated
with check (
  bucket_id = 'avatars'
  and (storage.foldername(name))[1] = (select auth.uid())::text
  and not (select private.current_user_has_active_suspension())
);

drop policy if exists avatars_update_own on storage.objects;
create policy avatars_update_own
on storage.objects for update to authenticated
using (
  bucket_id = 'avatars'
  and (storage.foldername(name))[1] = (select auth.uid())::text
  and not (select private.current_user_has_active_suspension())
)
with check (
  bucket_id = 'avatars'
  and (storage.foldername(name))[1] = (select auth.uid())::text
  and not (select private.current_user_has_active_suspension())
);

drop policy if exists avatars_delete_own on storage.objects;
create policy avatars_delete_own
on storage.objects for delete to authenticated
using (
  bucket_id = 'avatars'
  and (storage.foldername(name))[1] = (select auth.uid())::text
  and not (select private.current_user_has_active_suspension())
);
