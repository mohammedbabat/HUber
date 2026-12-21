-- =============================================================
--  Autos aus der Liste (Stand 20.12.2026) anlegen
--  Ausführen NACH supabase-schema.sql (Supabase > SQL Editor > Run)
--  Kann mehrfach ausgeführt werden: vorhandene Kennzeichen werden aktualisiert.
-- =============================================================
insert into public.cars (nr, plate, drivers) values
  ( 1, 'HH-170', 'fourani mohammad'),
  ( 2, 'HS-109', 'Bashar + Eid'),
  ( 3, 'HM-108', 'Radwan + Haji'),
  ( 4, 'HB-170', 'ALI 2'),
  ( 5, 'HH-171', 'Mothana + amer'),
  ( 6, 'HA-170', 'abbas'),
  ( 7, 'HO-116', 'Ali'),
  ( 8, 'HR-113', 'Ramzi + Abdo'),
  ( 9, 'HN-108', 'Fadi + Osma Osman'),
  (10, 'JH-169', 'El ayachi + Yusuf'),
  (11, 'HZ-225', 'eyad'),
  (12, 'HS-120', 'Almussa + Bassam'),
  (13, 'HZ-110', 'Hadi + Samer'),
  (14, 'HB-114', 'Babat + hassan'),
  (15, 'HW-168', null),
  (16, 'HB-128', 'masoud + omar')
on conflict (plate) do update set nr = excluded.nr, drivers = excluded.drivers;
