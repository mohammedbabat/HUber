-- =============================================================
--  Tankbelege (Fahrer laden Beleg-Foto + km-Stand hoch)
--  Einfügen in: Supabase > SQL Editor > New query > Run
--  (nach supabase-schema.sql ausführen)
-- =============================================================

create table if not exists public.fuel_receipts (
  id         bigint generated always as identity primary key,
  driver_id  uuid   not null default auth.uid() references public.profiles(id) on delete cascade,
  car_id     bigint not null references public.cars(id) on delete cascade,
  date       date   not null,                        -- Tankdatum (Fahrer gibt es ein)
  km         int    not null check (km > 0),        -- km-Stand ist Pflicht
  liters     numeric(7,2)  not null,
  amount     numeric(10,2) not null,  -- Betrag in €
  photo_path text   not null,                        -- Datei im Bucket "tankbelege"
  note       text,
  created_at timestamptz not null default now()
);
create index if not exists fuel_receipts_driver_idx on public.fuel_receipts (driver_id, date desc);
create index if not exists fuel_receipts_car_idx    on public.fuel_receipts (car_id, date desc);

alter table public.fuel_receipts enable row level security;

-- Fahrer sehen nur eigene Belege, Admin sieht alle
drop policy if exists fuel_read on public.fuel_receipts;
create policy fuel_read on public.fuel_receipts for select to authenticated
  using (driver_id = (select auth.uid()) or public.is_admin());
-- Fahrer laden nur für sich selbst hoch
drop policy if exists fuel_insert on public.fuel_receipts;
create policy fuel_insert on public.fuel_receipts for insert to authenticated
  with check (driver_id = (select auth.uid()) or public.is_admin());
-- Ändern nur Admin
drop policy if exists fuel_update on public.fuel_receipts;
create policy fuel_update on public.fuel_receipts for update to authenticated
  using (public.is_admin()) with check (public.is_admin());
-- Löschen: Admin immer, Fahrer eigene nur innerhalb von 24 Std. (Vertipper)
drop policy if exists fuel_delete on public.fuel_receipts;
create policy fuel_delete on public.fuel_receipts for delete to authenticated
  using (public.is_admin() or (driver_id = (select auth.uid()) and created_at > now() - interval '24 hours'));

-- km-Stand vom Beleg automatisch beim Auto übernehmen (wenn höher)
create or replace function public.fuel_receipt_km()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  update public.cars set km = new.km where id = new.car_id and (km is null or km < new.km);
  return new;
end $$;
revoke execute on function public.fuel_receipt_km() from public, anon, authenticated;
drop trigger if exists fuel_receipt_km on public.fuel_receipts;
create trigger fuel_receipt_km after insert on public.fuel_receipts
  for each row execute function public.fuel_receipt_km();

-- ---------- Speicher für die Fotos (privat) ----------
-- Pfad: <user-id>/<datei>.jpg  -> jeder Fahrer hat seinen eigenen Ordner
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('tankbelege', 'tankbelege', false, 10485760, array['image/jpeg','image/png','image/webp','image/heic','application/pdf'])
on conflict (id) do nothing;

drop policy if exists tankbelege_read on storage.objects;
create policy tankbelege_read on storage.objects for select to authenticated
  using (bucket_id = 'tankbelege' and ((storage.foldername(name))[1] = (select auth.uid())::text or public.is_admin()));
drop policy if exists tankbelege_upload on storage.objects;
create policy tankbelege_upload on storage.objects for insert to authenticated
  with check (bucket_id = 'tankbelege' and (storage.foldername(name))[1] = (select auth.uid())::text);
drop policy if exists tankbelege_delete on storage.objects;
create policy tankbelege_delete on storage.objects for delete to authenticated
  using (bucket_id = 'tankbelege' and ((storage.foldername(name))[1] = (select auth.uid())::text or public.is_admin()));

-- Liter, Betrag und Tankdatum sind Pflicht (falls Tabelle schon existierte)
alter table public.fuel_receipts alter column date drop default;
alter table public.fuel_receipts alter column liters set not null;
alter table public.fuel_receipts alter column amount set not null;
alter table public.fuel_receipts drop constraint if exists fuel_liters_pos;
alter table public.fuel_receipts add constraint fuel_liters_pos check (liters > 0);
alter table public.fuel_receipts drop constraint if exists fuel_amount_pos;
alter table public.fuel_receipts add constraint fuel_amount_pos check (amount > 0);
