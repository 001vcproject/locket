-- Locket R-097 M10/M11: quota on UPDATE + anti-rollback.
--
-- M10: the per-user quota trigger (migration 4) fired only on
-- INSERT. The sync upsert's UPDATE path could grow ciphertext
-- bytes without bound, bypassing the quota entirely. The same
-- statement-level check now also runs after UPDATE.
--
-- M11: a stale or compromised session could UPDATE a sync
-- record back to an older version / older client stamp,
-- silently rolling back newer data on every device that pulls
-- it. Updates must now move the version forward, or be an exact
-- idempotent rewrite (same version, same ciphertext, same
-- stamps). The client's repair path re-pushes at a higher
-- version, so legitimate convergence is unaffected; a losing
-- concurrent push is rejected and reconciles on its next pull.
--
-- Apply after 20261225000005, in filename order. Idempotent:
-- safe to re-run.

-- ---------------------------------------------------------------------------
-- M10: quota also on UPDATE.
drop trigger if exists sync_records_quota_update on public.sync_records;
create trigger sync_records_quota_update
  after update on public.sync_records
  referencing new table as new_rows
  for each statement execute function public.enforce_sync_quota();

-- ---------------------------------------------------------------------------
-- M11: anti-rollback guard (extends guard_sync_record).
create or replace function public.guard_sync_record()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  if tg_op = 'UPDATE' and (
       new.user_id <> old.user_id
       or new.collection <> old.collection
       or new.id <> old.id
       or new.created_at <> old.created_at) then
    raise exception 'sync_record_immutable' using errcode = '42501';
  end if;
  if tg_op = 'UPDATE' then
    if new.version < old.version then
      raise exception 'sync_record_rollback' using errcode = '42501';
    end if;
    if new.version = old.version and (
         new.ciphertext is distinct from old.ciphertext
         or new.client_updated_at is distinct from old.client_updated_at
         or new.deleted_at is distinct from old.deleted_at) then
      raise exception 'sync_record_rollback' using errcode = '42501';
    end if;
  end if;
  if new.client_updated_at < timestamptz '2000-01-01'
     or new.client_updated_at > now() + interval '1 day' then
    raise exception 'sync_record_stamp' using errcode = '22023';
  end if;
  if new.deleted_at is not null and (
       new.deleted_at < timestamptz '2000-01-01'
       or new.deleted_at > now() + interval '1 day') then
    raise exception 'sync_record_stamp' using errcode = '22023';
  end if;
  return new;
end;
$$;

revoke all on function public.guard_sync_record()
  from public, anon, authenticated;

drop trigger if exists sync_records_guard on public.sync_records;
create trigger sync_records_guard
  before insert or update on public.sync_records
  for each row execute function public.guard_sync_record();
