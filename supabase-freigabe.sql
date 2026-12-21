-- =============================================================
--  Freigabe neuer Konten: neu registrierte Nutzer warten, bis der
--  Admin sie annimmt. Admin kann ablehnen, blockieren, entsperren.
--  Einfügen in: Supabase > SQL Editor > New query > Run
--  (nach supabase-schema.sql und supabase-tankbelege.sql)
-- =============================================================

alter table public.profiles add column if not exists status text not null default 'pending';
alter table public.profiles drop constraint if exists profiles_status_check;
alter table public.profiles add constraint profiles_status_check check (status in ('pending','active','blocked'));
-- Wer schon da ist, bleibt aktiv
update public.profiles set status = 'active' where status = 'pending' and created_at < now();

-- aktiv = angenommen und nicht blockiert
create or replace function public.is_active()
returns boolean language sql stable security definer set search_path = public as $$
  select exists (select 1 from public.profiles where id = auth.uid() and status = 'active');
$$;
create or replace function public.is_admin()
returns boolean language sql stable security definer set search_path = public as $$
  select exists (select 1 from public.profiles where id = auth.uid() and role = 'admin' and status = 'active');
$$;

-- Neues Konto: wartet auf Freigabe (das allererste Konto wird Admin und ist sofort aktiv)
create or replace function public.handle_new_user()
returns trigger language plpgsql security definer set search_path = public as $$
declare first boolean := not exists (select 1 from public.profiles);
begin
  insert into public.profiles (id, name, role, status)
  values (new.id, coalesce(new.raw_user_meta_data->>'name', split_part(new.email,'@',1)),
          case when first then 'admin' else 'fahrer' end,
          case when first then 'active' else 'pending' end);
  return new;
end $$;
revoke execute on function public.handle_new_user() from public, anon, authenticated;

-- Ablehnen: Konto komplett löschen (nur wartende Konten)
create or replace function public.admin_reject_user(uid uuid)
returns void language plpgsql security definer set search_path = public as $$
begin
  if not public.is_admin() or uid = auth.uid() then raise exception 'Keine Berechtigung'; end if;
  if coalesce((select status from public.profiles where id = uid), '') <> 'pending' then
    raise exception 'Nur wartende Konten können abgelehnt werden';
  end if;
  delete from auth.users where id = uid;
end $$;
revoke execute on function public.admin_reject_user(uuid) from public, anon;
grant execute on function public.admin_reject_user(uuid) to authenticated;

-- ---------- Rechte: wer nicht aktiv ist, sieht und ändert nichts ----------
-- Profile: eigenes Profil immer (damit man „wartet“ / „gesperrt“ sieht), andere nur wenn aktiv
drop policy if exists profiles_read on public.profiles;
create policy profiles_read on public.profiles for select to authenticated
  using (id = (select auth.uid()) or public.is_active());
-- eigener Name änderbar, Rolle/Status nicht; Admin darf alles, aber sich nicht selbst sperren
drop policy if exists profiles_update on public.profiles;
create policy profiles_update on public.profiles for update to authenticated
  using (id = (select auth.uid()) or public.is_admin())
  with check (
    (public.is_admin() and (id <> (select auth.uid()) or (role = 'admin' and status = 'active')))
    or (id = (select auth.uid())
        and role   = (select p.role   from public.profiles p where p.id = (select auth.uid()))
        and status = (select p.status from public.profiles p where p.id = (select auth.uid()))));

drop policy if exists cars_read on public.cars;
create policy cars_read on public.cars for select to authenticated using (public.is_active());

drop policy if exists shifts_read on public.shifts;
create policy shifts_read on public.shifts for select to authenticated using (public.is_active());
drop policy if exists shifts_insert on public.shifts;
create policy shifts_insert on public.shifts for insert to authenticated
  with check (public.is_admin() or (driver_id = (select auth.uid()) and public.is_active()));
drop policy if exists shifts_update on public.shifts;
create policy shifts_update on public.shifts for update to authenticated
  using (public.is_admin() or (driver_id = (select auth.uid()) and starts_at > now() and public.is_active()))
  with check (public.is_admin() or (driver_id = (select auth.uid()) and public.is_active()));
drop policy if exists shifts_delete on public.shifts;
create policy shifts_delete on public.shifts for delete to authenticated
  using (public.is_admin() or (driver_id = (select auth.uid()) and starts_at > now() and public.is_active()));

drop policy if exists fuel_read on public.fuel_receipts;
create policy fuel_read on public.fuel_receipts for select to authenticated
  using (public.is_admin() or (driver_id = (select auth.uid()) and public.is_active()));
drop policy if exists fuel_insert on public.fuel_receipts;
create policy fuel_insert on public.fuel_receipts for insert to authenticated
  with check (public.is_admin() or (driver_id = (select auth.uid()) and public.is_active()));
drop policy if exists fuel_delete on public.fuel_receipts;
create policy fuel_delete on public.fuel_receipts for delete to authenticated
  using (public.is_admin() or (driver_id = (select auth.uid()) and created_at > now() - interval '24 hours' and public.is_active()));

drop policy if exists tankbelege_read on storage.objects;
create policy tankbelege_read on storage.objects for select to authenticated
  using (bucket_id = 'tankbelege' and (public.is_admin() or ((storage.foldername(name))[1] = (select auth.uid())::text and public.is_active())));
drop policy if exists tankbelege_upload on storage.objects;
create policy tankbelege_upload on storage.objects for insert to authenticated
  with check (bucket_id = 'tankbelege' and (storage.foldername(name))[1] = (select auth.uid())::text and public.is_active());
drop policy if exists tankbelege_delete on storage.objects;
create policy tankbelege_delete on storage.objects for delete to authenticated
  using (bucket_id = 'tankbelege' and (public.is_admin() or ((storage.foldername(name))[1] = (select auth.uid())::text and public.is_active())));
