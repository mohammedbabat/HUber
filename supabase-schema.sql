-- =============================================================
--  Flotten-App: Datenbank für Supabase
--  Einfügen in: Supabase > SQL Editor > New query > Run
-- =============================================================

create extension if not exists btree_gist;

-- ---------- Profile (Fahrer + Admins) ----------
create table if not exists public.profiles (
  id         uuid primary key references auth.users(id) on delete cascade,
  name       text not null default '',
  phone      text,
  role       text not null default 'fahrer' check (role in ('admin','fahrer')),
  created_at timestamptz not null default now()
);

-- Neues Konto -> automatisch Profil anlegen (Name aus der Registrierung)
create or replace function public.handle_new_user()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  insert into public.profiles (id, name)
  values (new.id, coalesce(new.raw_user_meta_data->>'name', split_part(new.email,'@',1)));
  return new;
end $$;

drop trigger if exists on_auth_user_created on auth.users;
create trigger on_auth_user_created
  after insert on auth.users
  for each row execute function public.handle_new_user();

create or replace function public.is_admin()
returns boolean language sql stable security definer set search_path = public as $$
  select exists (select 1 from public.profiles where id = auth.uid() and role = 'admin');
$$;

-- ---------- Autos ----------
create table if not exists public.cars (
  id                 bigint generated always as identity primary key,
  nr                 int,                           -- laufende Nummer (Liste)
  plate              text not null unique,          -- Kennzeichen
  drivers            text,                          -- Stammfahrer, z. B. "Bashar + Eid"
  model              text,                          -- Marke / Modell
  year               int,                           -- Baujahr
  vin                text,                          -- Fahrgestellnummer
  km                 int,                           -- aktueller km-Stand
  tuev_due           date,                          -- TÜV / HU fällig
  oil_due_date       date,                          -- Ölwechsel fällig (Datum)
  oil_due_km         int,                           -- Ölwechsel fällig (km)
  tires_due          date,                          -- Reifenwechsel fällig
  tire_type          text,                          -- Sommer / Winter / Ganzjahr
  wash_last          date,                          -- letzte Wäsche
  wash_interval_days int not null default 7,        -- Wäsche alle X Tage
  insurance_due      date,                          -- Versicherung / Konzession
  notes              text,
  active             boolean not null default true,
  created_at         timestamptz not null default now()
);

-- falls die Tabelle schon ohne diese Spalten angelegt wurde:
alter table public.cars add column if not exists nr int;
alter table public.cars add column if not exists drivers text;

-- ---------- Wartungs-Verlauf ----------
create table if not exists public.maintenance (
  id         bigint generated always as identity primary key,
  car_id     bigint not null references public.cars(id) on delete cascade,
  type       text not null check (type in ('tuev','oel','reifen','waesche','inspektion','reparatur','sonstiges')),
  date       date not null default current_date,
  km         int,
  cost       numeric(10,2),
  note       text,
  created_by uuid references public.profiles(id) default auth.uid(),
  created_at timestamptz not null default now()
);

-- ---------- Schichten ----------
create table if not exists public.shifts (
  id         bigint generated always as identity primary key,
  car_id     bigint not null references public.cars(id) on delete cascade,
  driver_id  uuid   not null references public.profiles(id) on delete cascade,
  starts_at  timestamptz not null,
  ends_at    timestamptz not null,
  note       text,
  created_at timestamptz not null default now(),
  check (ends_at > starts_at),
  -- ein Auto kann nicht zweimal gleichzeitig vergeben sein
  constraint car_no_overlap    exclude using gist (car_id with =,    tstzrange(starts_at, ends_at) with &&),
  -- ein Fahrer kann nicht zwei Schichten gleichzeitig haben
  constraint driver_no_overlap exclude using gist (driver_id with =, tstzrange(starts_at, ends_at) with &&)
);
create index if not exists shifts_starts_idx on public.shifts (starts_at);

-- =============================================================
--  Zugriffsrechte (Row Level Security)
-- =============================================================
alter table public.profiles    enable row level security;
alter table public.cars        enable row level security;
alter table public.maintenance enable row level security;
alter table public.shifts      enable row level security;

-- Profile: alle Angemeldeten sehen Namen; eigener Name änderbar; Admin darf alles
drop policy if exists profiles_read on public.profiles;
create policy profiles_read on public.profiles for select to authenticated using (true);
drop policy if exists profiles_update on public.profiles;
create policy profiles_update on public.profiles for update to authenticated
  using (id = auth.uid() or public.is_admin())
  with check (public.is_admin() or (id = auth.uid() and role = (select p.role from public.profiles p where p.id = auth.uid())));

-- Autos: alle lesen, nur Admin schreibt
drop policy if exists cars_read on public.cars;
create policy cars_read on public.cars for select to authenticated using (true);
drop policy if exists cars_admin on public.cars;
create policy cars_admin on public.cars for all to authenticated using (public.is_admin()) with check (public.is_admin());

-- Wartung: nur Admin
drop policy if exists maint_admin on public.maintenance;
create policy maint_admin on public.maintenance for all to authenticated using (public.is_admin()) with check (public.is_admin());

-- Schichten: alle sehen den Plan; Fahrer tragen nur sich selbst ein
-- und dürfen nur eigene, noch nicht begonnene Schichten ändern/löschen
drop policy if exists shifts_read on public.shifts;
create policy shifts_read on public.shifts for select to authenticated using (true);
drop policy if exists shifts_insert on public.shifts;
create policy shifts_insert on public.shifts for insert to authenticated
  with check (public.is_admin() or driver_id = auth.uid());
drop policy if exists shifts_update on public.shifts;
create policy shifts_update on public.shifts for update to authenticated
  using (public.is_admin() or (driver_id = auth.uid() and starts_at > now()))
  with check (public.is_admin() or driver_id = auth.uid());
drop policy if exists shifts_delete on public.shifts;
create policy shifts_delete on public.shifts for delete to authenticated
  using (public.is_admin() or (driver_id = auth.uid() and starts_at > now()));

-- =============================================================
--  NACH DER ERSTEN REGISTRIERUNG: sich selbst zum Admin machen
--  (E-Mail anpassen und nur diese Zeile ausführen)
-- =============================================================
-- update public.profiles set role = 'admin'
--   where id = (select id from auth.users where email = 'DEINE@EMAIL.de');
