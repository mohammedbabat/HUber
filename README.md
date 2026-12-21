# HUber – Flotte & Schichtplan

Web-App für 17 Autos: Fahrzeugdaten, Fälligkeiten (TÜV, Ölwechsel, Reifen, Wäsche, Versicherung) und Schichtplan (wer fährt wann welches Auto). Läuft im Browser, auch am Handy. Datenbank: Supabase.

## Rollen
- **Admin**: Übersicht mit allem, was fällig ist; Autos anlegen/bearbeiten; Wartung eintragen (setzt automatisch die nächste Fälligkeit); kompletter Schichtplan; Fahrer verwalten.
- **Fahrer**: eigene Schichten sehen; Schicht eintragen (nur freie Autos wählbar); eigene Schichten ändern/löschen, solange sie noch nicht begonnen haben.

## Tankbelege
- **Fahrer**: Menü „Tankbelege“ → „+ Tankbeleg“ → Foto vom Beleg machen oder auswählen, Auto wählen, dann **Tankdatum, km-Stand, Liter und Betrag** eintragen (alles Pflicht). Betrag, Liter und Datum liest die App nach dem Foto automatisch vom Beleg (Texterkennung direkt im Handy, kostenlos) und füllt sie grün vor; der Fahrer prüft und korrigiert bei Bedarf. Jeder Fahrer sieht nur seine eigenen Belege. Einen falschen Beleg kann er 24 Stunden lang selbst löschen.
- **Admin**: sieht die Belege aller Fahrer, filterbar nach Fahrer, Auto und Monat, mit Summe (€ und Liter).
- Der km-Stand vom Beleg wird automatisch beim Auto übernommen (wenn er höher ist).
- Fotos liegen privat im Supabase-Speicher (Bucket `tankbelege`) und werden vor dem Hochladen verkleinert. Einrichten: `supabase-tankbelege.sql` im SQL Editor ausführen.

Admins sind gleichzeitig Fahrer: Oben rechts wechseln sie zwischen **Admin-Bereich** (orange markiert) und ihrer eigenen **Fahrer-Seite** (eigene Schichten, eigene Tankbelege). Normale Fahrer sehen den Admin-Bereich nicht, auch die Datenbank lässt sie dort nichts lesen oder ändern.

Doppelbuchungen (ein Auto oder ein Fahrer zweimal zur gleichen Zeit) verhindert die Datenbank selbst. Schichten über Mitternacht gehen (z. B. 18:00–04:00).

## Einrichten (ca. 10 Minuten)
1. Auf [supabase.com](https://supabase.com) ein neues Projekt anlegen.
2. **SQL Editor → New query**: den Inhalt von `supabase-schema.sql` einfügen → **Run**.
3. Danach genauso `supabase-autos.sql` ausführen: legt die 16 Autos mit ihren Stammfahrern an. Dann `supabase-tankbelege.sql` für die Tankbelege.
4. **Project Settings → API**: `Project URL` und den `anon public` Schlüssel kopieren und oben in `index.html` bei `FLOTTE_CONFIG` eintragen.
5. Seite öffnen, mit deiner E-Mail registrieren.
6. Im SQL Editor die letzte Zeile aus `supabase-schema.sql` mit deiner E-Mail ausführen → du bist Admin.
7. Fahrer registrieren sich selbst auf der Seite und tauchen dann unter **Fahrer** auf.

Tipp: Unter **Authentication → Providers → Email** kannst du „Confirm email" ausschalten, dann müssen Fahrer keine Bestätigungs-Mail anklicken.

## Online stellen
Am einfachsten mit **GitHub Pages**: Repo → Settings → Pages → Branch `main`, Ordner `/ (root)` → Save. Die App ist dann unter `https://mohammedbabat.github.io/HUber/` erreichbar.

## Demo-Modus
Solange in `index.html` keine Supabase-Daten eingetragen sind, läuft die App im Demo-Modus mit den 16 Autos aus der Liste und Beispiel-Terminen. Die Daten bleiben nur im Browser. Oben kann man zwischen Admin und Fahrer wechseln.

## Auf dem Handy als App
Seite im Browser öffnen, dann:
- **iPhone (Safari):** Teilen-Symbol → „Zum Home-Bildschirm“.
- **Android (Chrome):** Menü ⋮ → „App installieren“ bzw. „Zum Startbildschirm hinzufügen“.

Danach startet HUber wie eine normale App mit eigenem Symbol. Am Handy ist das Menü unten, am PC oben; am PC zeigt der Schichtplan die ganze Woche als Tabelle (Klick in ein Feld = Schicht eintragen).
