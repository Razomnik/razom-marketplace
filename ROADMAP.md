# RAZOM – Roadmap

Stand: 01.12.2026 · Priorität: **Kontur 1 – Kunden-App (Telegram Mini App `/` und Bot `@RazomApp`)**.

Der offene Dolmetscher-Marktplatz (Auftragsbörse, Katalog, Tarife Start/Pro/Business, Registrierung neuer Dolmetscher)
wird hinter den Admin-Bereich **`/hub`** verschoben (Teil 62). Er bleibt im Code erhalten, ist aber für Kunden unsichtbar,
bis der Admin ihn im Hub ausdrücklich für alle freischaltet (`platform_settings.marketplace_public`).

Alles Frontend liegt weiter in `dolmetscherhub_standalone.html`, Datenbank-Änderungen in `supabase/migrations/**`
(laufen per GitHub Action), Bot-Logik in `supabase/functions/telegram-bot`.

---

## Kontur 0 – Trennung Kunden-App / Hub (Teil 62)

- [x] Route `/hub` (auch `#/hub`, GitHub Pages liefert `/hub` über `404.html` aus) – nur für die Rolle `admin`.
- [x] Ohne Hub: Kunden sehen nur „Meine Anfragen“, „Neue Anfrage“, „Mein Konto“ (Kabinett) und „Einstellungen“;
      kein Katalog, keine Dolmetscher-Registrierung auf der Startseite, Dolmetscher ohne Auftragsbörse.
- [x] Schalter im Hub: Marktplatz-Funktionen für alle freischalten (Standard: aus) und Vorschau nur im eigenen Browser.
- [x] Provisionen/Tarife (Teil 49/50) werden im Hub konfiguriert.

## 1. Kundenkarte und Treueprogramm (Teil 62)

- [x] Datenbank `profiles`: `birth_date`, `street`/`house_number`, `postal_code`, `city`, `orders_count`, `balance_eur`,
      `referral_code`, `referred_by`, `referrals_count`, `discount_percent`, `discount_name`, `discount_includes`,
      `birthday_coupon_eur`, `birthday_coupon_until`.
- [x] `admin_note` in eigener Tabelle `client_admin_notes` (nur Admin) – Kunden können ihre Profilzeile lesen,
      eine interne Notiz darf dort nicht stehen.
- [x] Schutz-Trigger: Kunden ändern nur Name, Geburtsdatum und Anschrift; Guthaben, Rabatt, Zähler und Empfehlungen
      nur Server/Admin. Jede Guthaben-Bewegung steht im Journal `client_balance_log`.
- [x] Empfehlungslink je Kunde (`?ref=RAZOM-1234` bzw. `t.me/RazomApp?startapp=ref-RAZOM-1234`), RPC `claim_referral`.
- [x] Kabinett des Kunden: aktive Rabatt-Stufe mit Leistungsumfang, Guthaben, Geburtstagsgutschein mit Ablaufdatum,
      Empfehlungen, Anzahl Anfragen, Rechnungsanschrift und Geburtsdatum (freiwillig, Art. 6 Abs. 1 lit. b/a DSGVO).
- [x] Guthaben/Gutschein bei einer neuen Anfrage anrechnen (RPC `apply_client_credit`), bei Storno automatisch zurück.
- [x] Admin: Kundenkarte in „Alle Nutzer“ (Rabatt, Guthaben, interne Notiz, Stammdaten).
- [x] Geburtstag (Teil 64): täglicher Job (pg_cron 07:00 UTC → `telegram-bot?cron=birthday`, SQL `razom_birthday_run`) –
      Glückwunsch per Bot (RU/UA/DE) und 20,00 € Gutschein, 30 Tage gültig, einmal pro Jahr; Betrag/Laufzeit im Admin, Testlauf-Knopf.

## 2. Flexible Termin-Erinnerungen (Teil 63)

- [x] Auswahl im Anfrage-Formular und in der Karte des aktiven Termins: 1 Woche, 24 Std., 2 Std., 1 Std. (Häkchen).
- [x] `orders.reminder_offsets` (Standard 24h + 2h), `order_reminders.kind` erweitert um `1w`, `1h`.
- [x] Planer (`pg_cron` alle 10 Min.) sendet exakt die gewählten Erinnerungen mit Adresse, Zeit, Sprache, Knopf „Связаться“ und Route.
      Pro Lauf höchstens die kleinste fällige Erinnerung (bei kurzfristiger Buchung keine Doppelnachrichten).

## 3. Saubere Kunden-App und Fehlerbehebungen (Teil 62)

- [x] Rumänisch (RO) aus dem Profil „Mykola Fedorinskyi“ und aus den Standardfiltern entfernt – nur DE, UA, RU.
- [x] Startwert im Schnell-Preisrechner 25,00 € – 35,00 € pro Stunde, im Admin änderbar
      (`platform_settings.quick_rate_min/max`).
- [x] KI-Assistent in der Mini App: Verlauf scrollt, Schnellfragen überdecken die Antwort nicht mehr.
- [x] Alle Anfragen gehen standardmäßig an den Standard-Dolmetscher (`platform_settings.default_translator_id`,
      vorbelegt mit Mykola Fedorinskyi).
- [x] Knopf „An Dolmetscher-Gruppe weitergeben“ in der Auftragskarte (Telegram, anonymisierte Ankündigung) – Teil 65.

## 4. Auto-Moderation der Nachrichtengruppe (Teil 65)

- [x] Admin → Telegram: Felder `news_group_id` und `translators_group_id` (in platform_settings, /chatid im Bot nennt die ID).
- [x] `telegram-bot`: Nachricht in der Nachrichtengruppe → Klassifikator (Stichwort-Heuristik DE/UA/RU, Millisekunden; KI optional später mit API-Schlüssel).
- [x] Anfrage: Nachricht löschen, strukturierte Ankündigung ohne Kontaktdaten in die Dolmetscher-Gruppe mit Knopf „Übernehmen“
      (Zusage geht mit Original und Kontakt des Autors privat an Admin/Standard-Dolmetscher), Hinweis an den Autor privat
      oder 15 s in der Gruppe mit Knopf zu `@RazomApp`.
- [x] Normale Kommentare bleiben unberührt.
- [x] Knopf „An die Dolmetscher-Gruppe weitergeben“ in der Auftragskarte des Dolmetschers (Teil 65).
- [x] Datenschutz: Abschnitt 9 ergänzt (Gruppen-Moderation, 30 Tage Speicherdauer, Geburtsdatum).

---

### Rechtliches (laufend)

- Geburtsdatum ist freiwillig, wird nur für den Geburtstagsgutschein genutzt und kann jederzeit gelöscht werden.
- Gutscheine/Rabatte mindern das Entgelt (§ 17 UStG) – auf der Rechnung des Dolmetschers als Rabatt ausweisen.
- Guthaben (Überzahlung) wird auf die nächste Rechnung angerechnet oder auf Wunsch erstattet.
