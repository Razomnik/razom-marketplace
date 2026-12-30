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
- [x] Empfehlungslink je Kunde (`https://app.razomhilfe.de/?ref=RAZOM-1234`; alte Links `startapp=ref-RAZOM-1234` zählen weiter), RPC `claim_referral`.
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

## 5. Telefon-Login, Kundenkartei, Gutscheine, Concierge-CRM (Teil 66)

- [x] Mini App: „📱 Telefonnummer teilen“ (`Telegram.WebApp.requestContact`, signiert) statt E-Mail; Bot `/start` bietet denselben Knopf
      (`request_contact`). Nummer wird normalisiert (`razom_phone_norm`: +49… / +380…) und mit `clients` abgeglichen.
      Gemeinsame Nummer (Familie) → Auswahl „Wer sind Sie?“; gesperrte Karten werden nicht angemeldet.
- [x] `clients` (Kundenkartei, auch ohne App-Konto): `legacy_crm_id`, `referred_by`, Zähler, Tarif, DSGVO-Einwilligung, Sperre, Kommentar.
      Kunden lesen nur über `my_client()` (Kommentar bleibt intern). Bestandsdaten-Seed NICHT im Repository (öffentlich).
- [x] Kunde ändert sofort Anschrift, E-Mail, Geburtsdatum, Standard-Erinnerungen; Name/Telefon nur per `profile_change_requests`
      (Bot-Nachricht an Admin mit ✅/❌, Liste in der CRM, Kunde wird benachrichtigt).
- [x] `client_coupons`: persönliche Einmal-Gutscheine, Promo-Codes (je Kunde einmal), Geburtstag (Teil 64 läuft jetzt darüber, nur mit Einwilligung).
      Ein Gutschein pro Anfrage (`apply_client_coupon`), Rückgabe bei Storno; Geschenk-Nachricht über `@RazomApp`.
- [x] Admin „Kunden & Aufträge“ (mobil, Startseite des Admins): Suche, Filter, Badges (Tarif, ✅/⏳, ⛔️, Guthaben), Karte mit
      Schnellaktionen (Guthaben ±, Tarif, Gutschein, DSGVO), offene Anfragen „Selbst übernehmen“ / „An die Dolmetscher-Gruppe“.
- [x] Knopf „Admin-Panel“ in der Mini App für zugeordnete Telegram-IDs (`admin_telegram`, Zuordnung unter CRM → Gutscheine & Tarife).
- [ ] Prozentwerte der Tarife eintragen (CRM → Gutscheine & Tarife; Standard 0 %).

## 6. Saubere Concierge-Kunden-App, Preisliste, Rabattregeln (Teil 67)

- [x] Startseite „Anfragen“ ohne Marktplatz-Blöcke (Schnellsuche, Situationen, Garantien, Schnellstart, Stundenpakete, erweitertes Formular):
      3 Schritte (Concierge), „➕ Neue Anfrage“, „💬 KI-Assistent“, Liste „Meine Anfragen“ mit Fortschritt ohne Börse/Stripe.
- [x] Unten nur 3 Reiter: Anfragen · Neu · Meine Karte. Einstellungen/DSGVO (Art. 15/17) über „Meine Karte“ erreichbar.
- [x] „Meine Karte“: Guthaben, Tarif in Euro-Stufen, Gutscheine, Empfehlungslink, Daten, Änderungsanträge, „💡 Idee vorschlagen“,
      „🛠 CRM / Admin“ für das zugeordnete Telegram (@razom_hilfe).
- [x] Formular mit 5 Leistungen (Begleitung, Telefonat, Terminvereinbarung, Formular/Brief, Beratung), Preis exakt nach `price_list`:
      Mindestbeträge, Fahrtkosten 0,30 €/km ab dem 11. km (Schätzung per PLZ ab Ludwigsburg), Wochenend-/Außer-Haus-Zuschlag, Extras.
- [x] Rabatte: genau eine (die beste) Vergünstigung – Tarif (Familie −20/−10/−5, Freunde −10/−5, Standart −5, Immer 20 € bis 1,5 Std.),
      Einmal-/Geburtstagsgutschein oder Willkommens-/Empfehlungsrabatt −5 € (nur ohne anderen Tarif/Gutschein); ab 25 €, Endbetrag nie unter 20 €.
      `apply_client_coupon` begrenzt serverseitig ebenso.
- [x] KI-Assistent nennt Preise aus der Preisliste.
- [x] CRM → „Preise“: Preisliste bearbeiten/ergänzen, Rabatt-Einstellungen, Geschäftszeiten, Kontakt der Gruppe; Tarif-Stufen unter „Gutscheine & Tarife“.
- [x] „📤 An die Dolmetscher-Gruppe senden“ mit Vorlage von Razom Hilfe (Datum, Ort/PLZ, Sprache, Format, Satz, Kontakt @razom_hilfe) –
      ohne Telefon, Straße oder Namen des Kunden; Vorschau in der Auftragskarte.
- [x] Preisliste ergänzt (Teil 68): 29 Positionen; Fahrtkosten hin und zurück (erste 10 km frei), Geschäftszeiten 09:00–17:00
      + Feiertage Baden-Württemberg, Willkommens-/Empfehlungsrabatt −5 € nur für die erste Anfrage.

## 7. Strategie und Verbindung zu AppSheet (Teil 68)

- Kunden-App (`/`) bleibt stabil und getrennt. Zahlungen, Quittungen und Rechnungen führt Razom Hilfe vorerst in **AppSheet**;
  neue CRM und Marktplatz entstehen später isoliert unter `/hub`.
- [x] Jede neue Anfrage → Telegram-Zusammenfassung an den Admin (Name, Telefon, Adresse, Termin, Leistung, Endbetrag mit Rabatt)
      mit Knopf „📤 Отправить в группу переводчиков“ (einmalig je Anfrage, `orders.admin_notified_at`).
- [x] CRM: „📥 Export Kunden (CSV)“ und „📥 Export Anfragen (CSV)“ für Google Sheets / AppSheet.

---

## 8. Admin-Bindung, AppSheet-Warteschlange, Erstregistrierung, KI-Wissen, Geschenk-Gutschein (Teil 69)
- [x] Admin-Zugang: maßgeblich ist die numerische Telegram-ID (admin_telegram). @razom_hilfe bzw. +49 176 26819653 dienen nur einmalig als Start-Kennung (admin_bootstrap), danach zählt allein die festgelegte ID; Migration bindet bekannte IDs sofort.
- [x] „📋 AppSheet“ in der CRM (auch unter /admin/appsheet – über die 404-Kopie der App): neue Anfragen und neue/geänderte Kunden in der Spaltenfolge der AppSheet-Tabelle, 📋 je Feld, „Zeile kopieren (TSV)“, „Erledigt: in AppSheet eingetragen“ (Archiv), CSV aller neuen. Kunden kommen bei Änderung der Tabellenfelder automatisch zurück (Prüfsumme).
- [x] Bot: Karte jeder neuen Anfrage mit „📤 In die Gruppe“ und „🛠 Открыть в Админке“.
- [x] Erstregistrierung (ohne DSGVO-Einwilligung oder ohne Namen in Latein): Name wie im Ausweis + Einwilligung, gespeichert mit Datum; Bestandskunden mit Einwilligung sehen den Schirm nicht.
- [x] Formular: AGB-Haken (inkl. Verlegung/Absage) Pflicht; Rechnungsanschrift Pflicht ab 250 € (§ 14 UStG); keine Unterauswahl bei „Persönlich“; Seniorentarif und Sonder-Briefe nicht im Kundenformular (Schalter „Im Kundenformular“ in den Preisen); Terminvereinbarung 5 €; Erinnerungen immer offen; Hinweis „erste 10 km frei, danach 0,30 €/km“; Foto des Briefs (Texterkennung auf dem Gerät, Tesseract.js); Adresssuche Photon/OSM mit Entfernung nach Koordinaten.
- [x] Privater Google-Kalender (.ics): Adresse nur in admin_secrets, Edge Function liefert nur „belegt“-Zeiten; weicher Hinweis, Senden bleibt möglich.
- [x] Profil: Geburtsdatum einmal selbst, danach Änderungsantrag (Bot-Knöpfe wie bei Name/Telefon); zusätzliche Kontakte.
- [x] Geburtstags- und Geschenkgutscheine dürfen einen Termin bis 0,00 € abdecken; „🎉 Gutschein 20 € schenken“ in der Kundenkarte; Konfetti und Karte beim nächsten Öffnen (einmal je Gutschein, coupon_seen).
- [x] KI-Wissensbasis ai_faq (Editor „🧠 KI-Wissen“), Antwort zuerst aus der Liste, Schnellfragen; „Wer zahlt beim Jobcenter?“ entfernt; Sprachwechsel baut die Concierge-Seiten neu auf (keine ukrainischen Reste unter RU).
- [ ] Offen: Serienereignisse (RRULE) im Kalender werden noch nicht ausgewertet.

### Teil 87: Einfaches Kunden-Kabinett zum Übergeben (2026-12-20)

- [x] Kunde: „📄 Meine Belege“ in „Meine Karte“ und „📄 Beleg anfordern“ an bestätigten/erledigten Anfragen – Rechnung, Quittung oder Zahlungsbestätigung, zu einer Anfrage oder für einen Monat; fertige PDFs zum Öffnen (privater Bucket client-docs).
- [x] Admin: Meldung im Bot mit ✅/❌; mit dem PDF auf die Meldung antworten = erledigt + Kunde bekommt das PDF. In der App: Aufträge → „📄 Belege“ (Zeile für AppSheet, PDF hochladen, erledigt/ablehnen). Buchhaltung bleibt in AppSheet.
- [x] Guthaben und Rabatt werden beim Öffnen von „Meine Karte“ frisch geladen.
- [x] Automatische Verknüpfung: Karten mit DSGVO-Einwilligung (Papier/mündlich/Bestand) werden dem App-Konto mit derselben von Telegram bestätigten Nummer zugeordnet (auch nachträglich; nicht bei mehreren Karten mit derselben Nummer).

### Rechtliches (laufend)

- Geburtsdatum ist freiwillig, wird nur für den Geburtstagsgutschein genutzt und kann jederzeit gelöscht werden.
- Gutscheine/Rabatte mindern das Entgelt (§ 17 UStG) – auf der Rechnung des Dolmetschers als Rabatt ausweisen.
- Guthaben (Überzahlung) wird auf die nächste Rechnung angerechnet oder auf Wunsch erstattet.

### Teil 99: Anfrage ohne Registrierung (2026-12-21)

- [x] Öffentliche Seite `#anfrage` (DE/UA/RU): Name, Telefon, Sprache, Wunschtermin (freiwillig), Beschreibung, DSGVO-Einwilligung. Angemeldete Kunden landen im normalen Formular.
- [x] Speicherung nur über `telegram-bot?web=request` → RPC `razom_web_request` (service_role). Spamschutz: verstecktes Feld, Mindestzeit, 5/Std. und 10/Tag je IP, 3/Tag je Telefonnummer, 60/Std. gesamt.
- [x] Admin: Bot-Meldung und Karte mit „🌐 Von der Website“; keine automatische Weitergabe in die Dolmetscher-Gruppe (Nummer ungeprüft).
- [x] Datenschutz 10g; Anfragen ohne Auftrag werden nach 180 Tagen gelöscht.

### Teil 100: Preisliste am Handy (2026-12-21)
- [x] Admin → Einstellungen → Preisliste: Gruppen als Akkordeon mit Anzahl, Suche (DE/RU/UA), Gruppen-Filter.
- [x] Felder öffnen sich erst beim Antippen einer Leistung; gespeichert wird nur diese. „+ Leistung hinzufügen“ oben, Schlüssel automatisch.

### Teil 101: Ein Chat für alles (2026-12-21)
- [x] „Schreiben Sie uns“, „Schreiben zur Anfrage“ und KI-Assistent öffnen dasselbe Vollbild (Höhe folgt der iOS-Tastatur); „Bitte später erneut versuchen“ entfällt.
- [x] Nachricht → Bot-Chat des Inhabers; seine Antwort auf diese Nachricht erscheint in der App (App zu → zusätzlich per Telegram).
- [x] Einstellungen → 💬 Chat: Rufbereitschaft nach Arbeitszeit (Mo–Fr 09–18, Feiertage BW frei) / nicht im Dienst / immer da, Wartezeit bis zur KI (15 Min.).
- [x] Tabellen `client_chat*`, 180 Tage, DSGVO-Datenkopie und Löschung, Datenschutz 10h.

### Teil 103: Weitergabe an Kollegen, Rechnungen und Termine des Kunden (2026-12-21)
- [x] Bot-Meldung „Новая заявка“ kürzer: ohne Geburtsdatum, Adress-Hinweis und Endbetrag; Kommentar bleibt.
- [x] „👥 Переслать коллеге“ (Bot und Auftragskarte): Nachricht ohne Name, Telefon und Straße zum Weiterleiten → Kollege bestätigt die Vertraulichkeit → Admin gibt frei → erst dann Kontaktdaten. Nachweis in `order_handovers` (180 Tage), Datenschutz 10i.
- [x] Admin: AppSheet-Karte zeigt nur Datum, Leistung, Adresse und Betrag (kopierte Zeile behält alle Spalten); Einzelfelder in der Auftragskarte zugeklappt.
- [x] „Ich brauche eine Rechnung“ ohne Anschrift möglich; ab 250 € weisen Anfrage-Karte und Telegram auf die fehlende Anschrift hin.
- [x] Kunde: „Meine Rechnungen und Termine“ – jeder Termin mit seinen Belegen, ohne Zeitgrenze. Admin: Kundenkarte → „Rechnung oder Quittung senden“.
- [ ] Offen: automatische Übernahme der fertigen PDFs aus AppSheet / Google Drive (Apps Script), sobald Tabellenaufbau und Ordner feststehen.

### Teil 104: „Meine Karte“ übersichtlich (2026-12-21)
- [x] Guthaben, Gutscheine und Rabatt stehen oben; Meine Daten, Rechnungen und Termine, Abo und Datenschutz öffnen sich als Fenster („Taschen“).
- [x] Rechnungen, Quittungen, Zahlungsbestätigungen und Termine nach Gruppen; Beleg anfordern im selben Fenster.
- [x] „Aufs Handy laden“ ist nur noch ein Knopf; „Freunde einladen“ bleibt offen mit einem Link und „Teilen“.
- [x] Datenkopie (Art. 15/20 DSGVO) zuerst lesbar in der Sprache des Kunden, inkl. Belegwünschen; vollständige JSON-Datei als zweite Wahl.

### Teil 105: Stundenpakete nach Stundensatz, Chat statt Tickets (2026-12-22)
- [x] Pakete aus `hour_plans` (Stunden × €/Std. − Ersparnis, Standard 30 €/Std.); Admin → Einstellungen → „⏱ Stundenpakete“: Satz für alle, Stunden, Ersparnis, Gültigkeit, Namen, aktiv.
- [x] Gekaufte Zeit in `client_hour_packages`, getrennt von Abo-Minuten; die Minuten-Knöpfe der Kundenkarte ziehen automatisch ab. Gutschreiben (bar/Überweisung) und Storno in der Kundenkarte.
- [x] Kunde: „Hilfe und Tickets“ öffnet den gemeinsamen Chat; „Schnellzugriff“ entfällt. AGB § 11 angepasst.
- [ ] Später (/hub): Jeder Dolmetscher legt eigene Pakete und Stundensätze fest.

### Teil 106: Neue Anfrage im Chat, Beleg an der Anfrage, Archiv je Anfrage (2026-12-22)
- [x] „+“ öffnet den gemeinsamen Chat: Der KI-Assistent antwortet sofort (auch in der Arbeitszeit), fragt die Angaben ab und bietet einen Kommentar an; unten „Selbst ausfüllen“. Der Mini-Chat im Formular ist entfallen.
- [x] Rechnung oder Quittung nur noch an der Anfrage; die Art folgt der Anfrage (Admin-Auswahl → vorhandener Beleg → Haken „Rechnung nötig“ → Quittung).
- [x] `order_requests`: Kommentar und Chat je Anfrage bis Ende des dritten Folgejahres; Kunde kann jede Anfrage einzeln ansehen und als Datei speichern (Datenschutz 10j).

### Teil 107: Nur fertige Anfragen an den Inhaber, Angaben sofort erkennen (2026-12-22)
- [x] Nachrichten aus dem Chat gehen nicht mehr einzeln an den Inhaber: Er bekommt die fertige Anfrage. Weitergeleitet wird nur, was er selbst beantworten muss (Nachricht zu einer Anfrage, Bitte um Rückruf, Beschwerde, KI ohne Antwort im normalen Chat).
- [x] Russisch oder Ukrainisch geschrieben → diese Sprache ↔ Deutsch, ohne Rückfrage.
- [x] Der einfache Assistent erkennt Datum ohne Jahr, Uhrzeit, Straße und Ort in Kyrillisch und mit Tippfehlern, Stelle bzw. Fachrichtung; er fragt nur Fehlendes, jede Angabe höchstens einmal, nie die PLZ. KI-Vorgaben ebenso.
- [x] Einstellungen → „💬 Chat“ zeigt, ob die KI arbeitet oder warum nicht (`razom_cron_cfg.ai_state`; auch im Deploy-Protokoll als `ai`).

### Teil 108: Geführte Anfrage ohne kostenpflichtige KI (2026-12-22)
- [x] Entscheidung des Inhabers: vorerst keine bezahlte KI. Der Assistent mit festen Fragen ist der normale Weg: ein Satz genügt, Fehlendes wird einzeln mit Knöpfen erfragt (Anliegen, Art, Datum, Uhrzeit, Stadt, Straße, Hausnummer, Seiten), dann Entwurf mit Kommentar und „ändern“-Knöpfen.
- [x] Fragen aus der Wissensbasis beantwortet die App selbst; was sie nicht kann, geht an den Inhaber.
- [x] Name überall nur noch RAZOM (Kopfzeile, `#anfrage`, Fußzeile, Titel, Rechtstexte, PDFs) statt DolmetscherHub.
- [x] Hinweise auf KI und Schlüssel entfernt. Wird `ANTHROPIC_API_KEY` später gesetzt, antwortet wieder die KI; dann den Absatz „ausgeschaltet“ im Datenschutz (Teil 108) entfernen.

### Teil 109: Anliegen freiwillig, AGB für die eigene Leistung (2026-12-22)
- [x] Assistent: erste Frage ist nur noch „persönlich, Telefon oder Video“; „Worum geht es?“ ist freiwillig („Klären wir später“). Briefe und Dokumente sind kein Angebot mehr im Assistenten: wer danach fragt, bekommt zuerst ein Gespräch.
- [x] Kunden sehen eigene AGB: Vertragspartner ist Razom Hilfe (keine Vermittlung). Impressum, Widerrufsbelehrung, Datenschutz, Zahlungsseite und Auftragsbestätigung (PDF) passen dazu (`l109Doc`, `l109Own`).
- [x] Die Marktplatz-Fassung in `LEGAL_DOCS` bleibt für Dolmetscher-Konten und für `marketplace_public = true`.
- [ ] Vor dem Start des Marktplatzes: AGB für beide Fälle (eigene Leistung und Vermittlung) nebeneinander regeln; anwaltliche Prüfung.

### Teil 110: Neuer Firmenname „Razom“ (2026-12-22)
- [x] Betreiber heißt „Razom, Inh. Mykola Fedorinskyi“: Impressum, AGB, Widerruf, Datenschutz, Einwilligungen, neue Rechnungen und XRechnung, Auftragsbestätigung, DSGVO-Datenkopie, Kalender.
- [x] Ausgestellte Rechnungen bleiben unverändert. E-Mail info@razomhilfe.de und Domain razomhilfe.de bleiben.
- [x] Ehrenamtliche Hilfe: pausiert, nirgends sichtbar (Teil 111).

## Teil 111: Spamschutz, Pause der ehrenamtlichen Hilfe (22.12.2026)
- [x] Kunde: höchstens 5 Anfragen je Stunde, 10 je Tag, 8 offene; doppelte und sinnlose Anfragen werden abgewiesen. Website: gesperrte Nummern, Links, Wiederholungen, insgesamt 30 je Stunde.
- [x] Chat: Grenzen je Minute/Stunde/Tag, Wiederholungen und Zeichenmüll gehen nicht an Telegram.
- [x] „🚫 Заблокировать“ in Telegram und an der Anfrage; Liste und Freigabe in Einstellungen → 💬 Chat. Datenschutz 10k.
- [x] Ehrenamt (Teil 98) pausiert: `L98.paused`, `hilfe_public = false`; Daten und Code bleiben.

## Teil 112: Abgelaufene Anfragen (22.12.2026)
- [x] Termin vorbei und nicht übernommen: automatisch geschlossen, Anzeige „Abgelaufen – nicht übernommen“ (`razom_orders_expire`, stündlich). Vom Kunden abgesagt bleibt „Storniert“.
- [x] Bestätigter Termin in der Vergangenheit: „Termin vorbei“, keine Absage und Erinnerung mehr; Admin wird an „Termin durchgeführt“ erinnert.

## Teil 113: Telegram-Anmeldung in zwei Schritten (23.12.2026)
- [x] Installierte App: „Mit Telegram anmelden“ zeigt zuerst groß die zweistellige Zahl; t.me öffnet sich erst mit dem Knopf „Telegram öffnen“ (auf dem iPhone verdeckte das Fenster die Zahl).
- [x] Abfrage läuft weiter; bei Rückkehr in die App wird sofort nachgefragt, eine von iOS eingefrorene Abfrage blockiert nicht mehr.

## Teil 114: „Meine Rechnungen und Termine“ mit Reitern (23.12.2026)
- [x] Reiter „Aufträge“: Monate mit Zahlen (erledigt, wartend, Summe), aktueller Monat offen, Filter; Reiter „Rechnungen“: offener Betrag, Filter, Status, PDF.
- [x] „PDF anfordern“ mit einem Tipp; Meldung im Bot mit Art, Auftrag und Rechnungsanschrift. Die Art (Rechnung/Quittung) folgt weiter dem Auftrag (Teil 106).
- [x] Zahlungsvermerk des Admins an der Auftragskarte (`orders.pay_mark`, `crm_order_pay_mark`); ohne Beleg keine Behauptung „nicht bezahlt“.

## Teil 115: Kundenkonto, Kategorien, Stornierte (24.12.2026)
- [x] „Guthaben“ = eigenes Geld + Euro-Gutscheine; ein Geschenk steht sofort auf dem Konto. Tipp auf das Konto öffnet den Verlauf wie in einer Bank-App (`client_balance_log`).
- [x] Admin zieht im Fenster „Leistung und Preis festlegen“ vom Kundenkonto ab (`crm_order_credit`), Teilbeträge möglich; Storno bucht zurück, Verfall wird gebucht (`razom_coupons_expire`, stündlich).
- [x] Grenze für Geschenke/Gutscheine in Prozent (`credit_max_percent`, Standard 100 = aus): Einstellungen → Boni.
- [x] „Ihre Kategorie“ (Razom Standart / Freunde / Familie) statt „−5 €“; Rabatt der Kategorie wird im Preisfenster vorgeschlagen.
- [x] Stornierte Anfragen hinter dem Knopf „Stornierte“; abgelaufene („niemand hat übernommen“) wandern 7 Tage nach dem Termin dorthin.

## Teil 116–118: „Meine Daten“ und Änderungsanträge (24.12.2026)
- [x] Liste mit antippbaren Zeilen, freiwillige Zusatzangaben (`clients.extras`), Datenschutz 10l (Teil 116).
- [x] Geburtstagsgutschein genau am Geburtstag, gespeichertes Datum nur per Antrag, 335 Tage Abstand (Teil 117).
- [x] Ein Tipp öffnet genau ein Feld unter der Zeile, Fehler steht am betroffenen Feld (Teil 118).
- [x] Der Bot bestätigt kleine Namenskorrekturen und über Telegram bestätigte Nummern selbst (`_shared/pcr_rules.ts`, `razom_pcr_decide_v`); Geburtsdatum und Zweifelsfälle entscheidet der Admin.
- [x] Neuer Antrag ersetzt den alten; Knöpfe unter alten Nachrichten bestätigen nichts mehr.

## Teil 120: Chats in der Administration, dringende Fragen (24.12.2026)
- [x] Kunden → „💬 Chats“: Liste aller Gespräche, Antwort direkt in der App; Zähler am Reiter „Kunden“. Öffnet sich auch aus Kundenkarte, Anfrage und Telegram (`startapp=achat_<Kunde>`). Antwort per Telegram-Reply bleibt möglich.
- [x] Arbeitszeit Mo–Fr 09:00–17:00. Außerhalb: Hinweis auf der Startseite und im Chat „nur hier in der App, nur in dringenden Fällen“; „Dringende Frage“ geht mit Ton an den Inhaber (`client_chat.urgent`), sonst hilft der Assistent.
- [x] Außerhalb der Arbeitszeit steht die Antwort nur in der App; Telegram meldet dem Kunden nur, dass sie da ist. Datenschutz 10n.

## Teil 121: Geburtstagsgeschenk 10 €, Mindestauftrag 20 € sichtbar (24.12.2026)

- [x] Geburtstagsgeschenk 10 € statt 20 € (Einstellung, Standard, Vorgabe beim Verschenken); ausgegebene Gutscheine bleiben unverändert.
- [x] Hinweis „Der Mindestauftrag beträgt immer 20 €, auch mit persönlichem Rabatt“ in Karte, Konto, Kategorie, Geburtsdatum, Geschenk-Fenster und Bot-Nachricht.

## Teil 122: Geburtstagskarte, Geschenk-Link, Meinung (24.12.2026)

- [x] Karte mit Gutschein als Bild, im Browser gezeichnet (kein KI-Dienst): Kunde im Geschenk-Fenster, Konto und Boni; Admin an der Kundenkarte, unter Kunden → 🎂 Geschenke und per Bot-Nachricht am Geburtstag (`startapp=bcard_<Kundenkarte>`).
- [x] Geschenk-Link für Menschen ohne App (`t.me/<Bot>?start=gift_<Code>`, `gift_invites`): 21 Tage, einmal, ohne Name und Nummer auf dem Server. Zählt als Geburtstagsgutschein (335 Tage Abstand, Teil 117), daher kein doppeltes Geschenk.
- [x] „Ihre Meinung zu RAZOM“ in „Meine Karte“ (`client_opinions`): freiwillig, nie Bedingung für ein Geschenk; Veröffentlichung nur mit Häkchen, Hinweise dazu für den Admin (§§ 5a, 5b UWG). Datenschutz 10o.
- [x] Sterne aus der App (Teil 95) werden dem Inhaber jetzt wirklich gemeldet; `tgbApi` ließ Kunden nicht durch.
- [ ] Öffentliche Anzeige von Meinungen (erst wenn Nik es möchte).

## Teil 123: Antworten an den richtigen Kunden, Meldungen oben (24.12.2026)

- [x] Bot: Schreibt der Inhaber ohne „Ответить“, fragt der Bot, wem die Nachricht gehört, und sendet erst nach dem Knopf. Nach jeder Antwort steht da, wer sie bekommen hat (Name und letzte Ziffern der Nummer).
- [x] Hat der Kunde den Chat kurz vor der Antwort geschlossen, kommt die Telegram-Meldung jetzt nach 10 Sekunden (vorher ging sie verloren).
- [x] App: Meldungen oben statt über der Leiste; „Neue Antwort von RAZOM“ öffnet den Chat und steht auch in der Glocke, Erinnerungen führen zur Karte des Termins, „Neue Nachricht von einem Kunden“ zum Gespräch.

## Teil 124: Wischen in der Administration (24.12.2026)

- [x] Kunden: nach rechts +1 Anruf / +1 Termin, nach links Chat, Anrufen, Mehr. Die drei Knöpfe der Zeile gibt es auf dem Telefon nicht mehr (mit Maus schon); ohne Wischen geht alles über die Kundenkarte.
- [x] Anfragen (Liste und Tagesansicht): nach rechts Übernehmen / Durchgeführt / Kalender, nach links Chat, Preis, Absagen.
- [x] Ganz durchwischen löst nur +1 Anruf und Chat aus; alles andere braucht danach einen Tipp, „Absagen“ öffnet das Fenster mit Grund. Nach jedem +1 steht „Rückgängig“ in der Meldung (`crm_usage_undo`).

## Teil 125: Kundenkarte mit voller Kontrolle, zwei Gruppen (24.12.2026)

- [x] Kundenkarte mit fünf Bereichen: Schnell, Daten, Zugang, Rechnungen, Statistik. Bestehende Bausteine (Teil 66, 71, 87, 103, 111, 114) sind einsortiert, nicht doppelt gebaut.
- [x] Daten: Der Inhaber ändert jedes Feld direkt unter der Zeile (`crm_client_set`), ohne Änderungsantrag. Protokoll `client_change_log` mit Feld, Zeit, alt/neu (12 Monate; Änderungen des Kunden nur Feld und Zeit).
- [x] Zugang: sperren mit internem Grund, mit einem Tipp entsperren (`crm_client_block`). Ein gesperrter Dolmetscher kann seine Sperre nicht mehr selbst aufheben.
- [x] Rechnungen: ausgegebene Belege sind unveränderlich, „Korrigieren“ erzeugt eine neue Fassung (`crm_doc_correct`, `corrects_id`). Was nur in AppSheet steht, fehlt hier.
- [x] Statistik aus Anfragen und Nutzung. Bewusst kein „letzter Besuch“: Die Analytik (Teil 83) ist pseudonym; stattdessen letzte Anfrage.
- [x] Kunden und Dolmetscher in zwei Listen (`clients.grp` ordnet nur die Kartei, keine Rechte). Datenschutz 10p.

## Teil 126: Anmeldung für Dolmetscher und Verwaltung (24.12.2026)

- [x] „Anmeldung mit E-Mail“ öffnet eine kurze Seite (`#login`): E-Mail, Passwort, Hilfe-Adresse, „Ich bin Kunde“. Danach Dolmetscher-Kabinett bzw. Admin-Panel.
- [x] Die alte Marktplatz-Startseite (Suche, Situationen, Städte, Registrierung) erscheint nur noch mit `marketplace_public = true`. Geschlossen sind auch: Abmelden, `#/hub`, `#register`, Zurück, Hub-Vorschau nach dem Abmelden, nicht mehr öffentliches Profil.
- [x] Ohne Verbindung zum Server: „Keine Verbindung“ mit „Erneut versuchen“ statt Startseite im Demo-Modus.
- [ ] „Passwort vergessen“ als Selbstbedienung fehlt (bisher per E-Mail an RAZOM).

## Teil 128: Konto per E-Mail mit Bestätigung (24.12.2026)

- [x] `#login` / `#register`: Umschalter „Anmelden / Konto erstellen“, Google und Apple (`signInWithOAuth`), E-Mail und Passwort (mind. 8 Zeichen), Ladeanzeige gegen Doppelklick. Neue Konten sind Kundenkonten.
- [x] Nach dem Absenden Hinweis statt Formular, „Erneut senden“ nach 60 s; derselbe Hinweis bei Anmeldung ohne Bestätigung; abgelaufener Link wird erklärt.
- [x] Seite in DE / EN / UA / RU (EN nur hier). Datenschutz 10q.
- [x] Kundenkonto per E-Mail landet ohne SMS-Prüfung in der App (kein SMS-Anbieter); die Nummer gilt weiter als unbestätigt und verknüpft keine Bestandskarte.
- [x] Vorlage `email-templates/confirm-signup.html`. Betreff: „Willkommen bei RAZOM – bitte E-Mail bestätigen / Please confirm your email“.
- [ ] In Supabase (nur Nik): SMTP, Vorlage, Redirect-URL, Google und Apple einschalten.
- [ ] „Passwort vergessen“ als Selbstbedienung.

## Teil 129: Registrierung für Dolmetscher in zwei Schritten, Bedingungen für Dolmetscher (24.12.2026)

- [x] `#dolmetscher` = Schritt 1: Name, Stadt, mindestens eine Sprache, E-Mail und Passwort, Haken für die Bedingungen. Freiwillig: Eilaufträge, Telefon / Video zum Festpreis (Mindestpreis `platform_settings.remote_min_price`, im Hub einstellbar). Ohne Foto runder Avatar mit dem ersten Buchstaben.
- [x] Schritt 2 „Bereit für Aufträge“ im Kabinett: Foto, Telefon, Anschrift, Steuernummer, IBAN, Stripe; einzeln speicherbar. Fehler als rosa Hinweis direkt über dem Knopf. Dolmetscher brauchen keine SMS-Bestätigung mehr.
- [x] `/partner-terms`: § 1–12 in DE / EN / UA / RU, Zustimmung mit Fassung und Serverzeit gespeichert.
- [x] Katalogfilter „Eilauftrag“, Festpreis im Katalog. Angebote nach Bewertung, dann Preis; kein bezahlter Vorrang mehr für Pro / Business (AGB § 11, § 12 angepasst).
- [ ] Vor dem Start: Prüfliste für Steuerberater und Jurist (privates Dokument im Projekt).

## Teil 132: Anleitung „Dolmetscher werden“ (26.12.2026)

- [x] `#werde-dolmetscher`: Hinweis „keine Rechts- oder Steuerberatung“, fünf Schritte, Pflicht-Haken, danach weiter zu `#dolmetscher` (Teil 129). DE / UA / RU.
- [x] Aufruf über die Rolle „Ich bin Dolmetscher“ und den Knopf „Dolmetscher werden“; `#dolmetscher` ohne Haken führt zur Anleitung. Nur bei `marketplace_public = true`, die Verwaltung sieht die Vorschau (Hub).
- [ ] Ausweis und Deutsch-Nachweis (B2) fragt das Formular aus Teil 129 noch nicht ab.
- [x] Beeidigte Dolmetscher sind willkommen (Entscheidung von Nik, 26.12.2026): Beeidigung nicht nötig, aber mit Dokument nachzuweisen (Teil 52).

## Teil 136: Arbeitsbereich und Admin-Bereich (27.12.2026)

- [x] Umschalter in der Kopfzeile, nur bei `role = admin`, Auswahl bleibt nach dem Neuladen. DE / UA / RU.
- [x] Arbeitsbereich: eigene Aufträge, Kalender, Zeiterfassung mit Betrag, Preisliste und Abos, Sprung zu neuen Anfragen.
- [x] Admin-Bereich: alle Teilnehmer (freischalten, Rolle, sperren), alle Aufträge (Filter, neu zuweisen, Streitfall), Plattform-Einstellungen.
- [x] Server: neue Spalten in `platform_settings`, `admin_member_set`, `admin_order_set`; Börse nur über `razom_market_orders()` ohne Name und Telefon.
- [ ] Bedingungen für Dolmetscher: Text zur Provision prüfen, wenn dauerhaft 0 % gelten sollen.
- [ ] Zeiterfassung liegt nur auf dem Gerät; bei Bedarf eine Tabelle dafür.

## Teil 137: Anfrage abbrechen, Einwilligung, Preis bestätigen (27.12.2026)

- [x] „Abbrechen“ unter „Anfrage senden“ (Assistent, Formulare, `#anfrage`): Entwurf leer, zurück zur vorigen Ansicht.
- [x] Einwilligung nach Art. 9 DSGVO nur bei Arztterminen oder Gesundheitsangaben im Text; sonst eine ruhige Zeile mit AGB und Datenschutz.
- [x] Angebote mit Tarif, Mindestzeit, Zuschlägen und Zahlungsart; Bestätigung vor der Bestellung.
- [x] Server: `price_confirmed_at`, `agb_accepted_at`, `billing_snapshot` (Trigger `orders_b137_terms`, danach unveränderlich).

## Teil 138: Bewertungen, Auftrag wiederholen, Status am Tag, Priorität (27.12.2026)

- [x] Tabelle `reviews`: nur der Kunde des Auftrags, nur nach Abschluss, einmal je Auftrag; Gäste lesen ohne Namen. Ausblenden durch die Verwaltung.
- [x] Kunde: „Aktiv“ / „Verlauf“, Auftrag wiederholen, Bewertung, Zusammenfassung (kopieren, drucken), Dolmetscher-Karte.
- [x] Katalog: Bewertung, erledigte Aufträge, Prüfzeichen Ausweis / B2, Filter Preis, Sortierung nach Bewertung und Aufträgen.
- [x] Status am Tag des Termins mit einem Tipp, Kunde sieht ihn sofort; „Dolmetscher wechseln / Problem melden“.
- [x] Priorität und Wellen (`priority_waves`, standardmäßig aus): App, Börse, Angebote (RLS) und Bot (`waveHold`).
- [x] Die Gruppe folgt nach dem Zeitfenster mit dem Nachhol-Lauf (alle 10 Minuten).
- [ ] Rechtlich prüfen: Priorität nach Rückgaben und Selbständigkeit der Dolmetscher.

## Teil 139: Belege, Zahlungen, Aufgaben (27.12.2026)

- [x] Positionen, Teil- und Mischzahlungen, Restbetrag, Status und Zahlungsart je Auftrag (nur über `razom_ws_*`).
- [x] Belege RE, QU, REQ, ST, MA mit festem Snapshot, Sperre nach dem Ausstellen, Druckvorlagen A4.
- [x] Aufgaben „Plan / Fertig“ mit Ampel, Zahlungserinnerung (kostenlos) und Mahnung mit Gebühr.
- [x] Arbeitsbereich: Aufträge (Liste / Monate), Aufgaben, Kunden.
- [ ] Startnummer für Belege eintragen.
- [ ] Steuerberater: § 19 ja / nein, Übergang der Nummern aus AppSheet, eigene Nummernkreise QU und ST, Mahngebühr.

## Teil 140: Einstellungen (27.12.2026)

- [x] Übersicht mit Bereichen: Meine Karte, Urlaub, Zahlungsdaten, Aussehen und Sprache, Daten und Konto.
- [x] Tabelle `translator_billing_profiles` (nur Inhaber und Admin), Gleichschritt von Steuernummer und § 19 mit dem Profil.
- [x] Urlaub: keine neuen Anfragen in Börse, Angeboten und erster Welle; direkte Anfragen und angenommene Aufträge bleiben.
- [x] Datenkopie JSON/CSV, Konto löschen erst ohne offene Aufträge und Rechnungen.
- [ ] Die Nachricht in der Telegram-Gruppe erreicht weiterhin alle Mitglieder, auch im Urlaub.

## Teil 141: Ein Knopf für den Bereich, Farben je Bereich (27.12.2026)

- [x] Statt zwei Knöpfen einer: links der aktuelle Bereich, rechts das Ziel. Schild „ADMIN“ entfernt, es lag über dem Knopf „Logout“.
- [x] Admin-Bereich bleibt Bernstein; Arbeitsbereich und Dolmetscher sind hellblau (hell und dunkel, Kontrast ab 4,5:1). Kundenfarben unverändert.
- [ ] Hintergrund, Schrift, Symbolfarbe und Hervorhebung in den Einstellungen (Teil 142).

## Teil 142: Eigenes Aussehen (27.12.2026)

- [x] Einstellungen → Aussehen: 5 Hintergründe, 3 Schriften (lokal eingebettet), größere Schrift, Farbe der Symbole, Hervorhebung mit Farbe oder aus, „Standard wiederherstellen“.
- [x] Am Konto gespeichert (`profiles.appearance`), alle Kombinationen in Dunkel und Hell auf Kontrast geprüft.

## Teil 143: Eigene Belegnummern (27.12.2026)

- [x] Je Dolmetscher und Belegart: Kürzel, Trennzeichen, Jahr, Stellen, letzte vergebene Nummer, Neustart im Januar oder durchlaufend, mit Vorschau.
- [x] Eine Vergabestelle auf dem Server (auch für Teil 44 und 49), keine doppelten Nummern: kein Neustart ohne Jahr, eigenes Kürzel je Belegart, Zähler nie zurück.
- [x] Storno, Zahlungsbestätigung und Mahnung haben eigene Zähler (vorher von der Rechnungsnummer abgeleitet).
- [ ] Letzte Nummern aus AppSheet eintragen (Nik), Nummernkreise mit dem Steuerberater abstimmen.

## Teil 144: Börse, persönliche Anfragen, Zeitplan (27.12.2026)
- [x] Menü im Arbeitsbereich: Meine Aufträge, Börse, Aufgaben, Kunden; „← Zurück“ auf allen Unterseiten und in Fenstern.
- [x] Börse zeigt allgemeine offene Anfragen, „Meine Aufträge“ bestätigte Termine und persönliche Anfragen (`orders.direct_request`).
- [x] Annehmen oder höflich ablehnen (DE/UA/RU), auf Wunsch weiter an die Börse; der Kunde wird informiert und kann selbst freigeben.
- [x] Zeitplan in den Einstellungen; ruhiger Hinweis „belegt“ im Kundenformular, Senden bleibt möglich.
- [ ] Börse für andere Dolmetscher öffnen (`marketplace_public`), erst auf Wunsch von Nik.

## Teil 156: Kompakte Börse und Preisbestätigung (27.12.2026)
- [x] Börse: eine kompakte Zeile je Anfrage (Datum, Adresse, Art, Sprachen, Entfernung), Antippen öffnet die volle Karte.
- [x] „Preis berechnen“ statt „Leistung und Preis festlegen“; geschätzte Entfernung vorbelegt, Rabatt eingeklappt.
- [x] Kunde bestätigt den Preis oder wartet auf ein anderes Angebot, in Telegram und in der App; „Ja“ mit Übersicht und „Zahlungspflichtig bestellen“ (§ 312j BGB).
- [ ] Mit echten Kunden auf dem Telefon prüfen; dasselbe für Angebote anderer Dolmetscher, sobald die Börse öffnet.

## Teil 155: Fünf Reiter und sichtbares Speichern (27.12.2026)

- [x] Arbeitsbereich: Börse, Aufträge, Zahlungen, Kunden, Einstellungen; Beschriftungen einzeilig ab 320 px, ⚙ in der Kopfzeile nur ohne diesen Reiter.
- [x] Einstellungen: grüne Meldung und „✓ Gespeichert“ auf dem Knopf.
- [x] Gespeicherter Startpunkt als eine Zeile mit „Ändern“.

## Teil 150: Zahlungskontrolle (27.12.2026)

- [x] „Aufgaben“ heißt „Zahlungen“: Warten auf Zahlung / Archiv (bezahlt), Dreiecke nach Dringlichkeit, roter Kreis ab 3 Tagen.
- [x] Erinnerung (kostenlos) und Mahnung per E-Mail, in der App, per Post über RAZOM oder selbst; jedes Schreiben ist ein eigener Beleg MA-…
- [x] Admin: Briefe zum Drucken und Aufgeben, Preis je Brief in den Einstellungen der Plattform.
- [x] Bedingungen für Dolmetscher und Datenschutz: Auftragsverarbeitung und Briefdienst; Hinweis zum Trinkgeld.
- [ ] Resend einrichten (sonst ist der Weg E-Mail gesperrt); Preis je Brief eintragen; Texte anwaltlich prüfen lassen.

## Teil 152: ⚙ Einstellungen in der Kopfzeile (27.12.2026)

- [x] Zahnrad neben der Sprachwahl für Dolmetscher und den Arbeitsbereich, von jedem Bildschirm aus erreichbar.
- [x] Acht Punkte: Karte und Daten (mit Startpunkt), Zahlungsdaten und Steuer, Zeitplan und Urlaub (mit Anzahlung), Tarife, Belegnummern, Aussehen, KI, Daten und Konto.
- [x] Karte und Urlaub auch im Arbeitsbereich des Admins (Standard-Dolmetscher-Konto).

## Teil 149: Vorkasse, Wege, Orte und Rückgabe an die Börse (27.12.2026)

- [x] Karte in der Börse aufgeräumt: nur „Auftrag übernehmen“, „Leistung und Preis festlegen“, „Chat“; Weiterleiten, Gruppe, Tabelle und Sperren nur im Admin-Bereich.
- [x] „Nur mit Anzahlung“ (Einstellungen): Status `awaiting_prepayment`, Kunde zahlt über Stripe oder lehnt ab, Frist 24 Stunden, sonst zurück an die Börse.
- [x] Entfernung und Fahrzeit vom vorigen Termin oder vom Startpunkt (Schätzung über Postleitzahlen, ohne bezahlte Dienste).
- [x] Durchschnittliche Dauer je Ort, nur Summen; Dauer wird nach dem Termin mit einem Tippen erfasst.
- [x] „Ich schaffe es nicht – zurück an die Börse“: Anzahlung geht vollständig zurück, Kunde wird informiert.
- [ ] Erste echte Anzahlung mit Stripe prüfen; Steuerberater: Rechnung über Anzahlungen.

## Teil 148: Einrichtung per KI (27.12.2026)

- Dolmetscher beschreiben Preise, Belegnummern, Zahlungsdaten und Arbeitszeiten mit Worten oder schicken ein Foto; die Vorschau zeigt alt und neu, gespeichert wird erst nach „Einstellungen übernehmen“ und nur im eigenen Konto.
- Knöpfe: oben in den Einstellungen, in vier Bereichen, bei der Preisliste des Admins und als Schritt für neue Dolmetscher („Später“ möglich).
- Eigene Leistungen (`translator_services`) mit allen Einheiten, Mindestbetrag je Auftrag als Hinweis im Auftrag.
- Mistral API (EU), Secret `MISTRAL_API_KEY`; Grenzen 10 je Tag und Dolmetscher, 300 je Monat für alle, änderbar unter Plattform.
- Offen: Schlüssel eintragen, erster echter Versuch mit Mistral, Test auf einem echten Telefon.

## Teil 146: Nummern über den Assistenten (27.12.2026)

- [x] Frage beim ersten Besuch im Arbeitsbereich, Text wird nach festen Regeln gelesen (ohne KI), Vorschau vor dem Speichern; ohne Antwort Start mit 001.
- [x] Monat in der Nummer (RE-2026-12-024), Neustart jeden Monat, jedes Jahr oder nie.
- [x] 15.–31. Dezember: Angebot, ab 1. Januar zu RE-JJJJ-001 / QU-JJJJ-001 zu wechseln; bis dahin rücknehmbar.
- [x] „AppSheet“ steht in keinem sichtbaren Text mehr.

## Teil 145: Vorauszahlung, Gutscheine und Trinkgeld (27.12.2026)

- [x] Kundenkarte und „Meine Karte“: Vorauszahlung und Gutscheine getrennt, Verlauf mit Stand nach jeder Buchung und Filter.
- [x] Auftrag: Gutschein auch in Teilen (Zeile „Rabatt / Gutschein“ auf RE, QU, REQ), Bezahlen mit Guthaben, Schild „Im Voraus bezahlt“.
- [x] Mehr bezahlt als offen: Trinkgeld oder Vorauszahlung. Einnahmen je Monat und Super-Analytik zeigen Trinkgeld extra.
- [ ] Steuerberater: § 19 UStG, Umsatzsteuer auf nicht zugeordnete Vorauszahlungen, Buchung von Trinkgeld.

## Teil 165 – Plan für heute (Admin-Bereich)
- [x] Karte oben in „Aufträge“: Dringendes zuerst (Auftrag ohne Dolmetscher, überfällige Rechnung, Beschwerde, Anmeldung, Prüfung), Entwürfe DE/UA/RU, Zahlen der letzten 24 Stunden. Feste Regeln, keine KI.

## Teil 166 – Gutscheine und Einladungen prüfen
- [x] Feste Regeln auf dem Server: Zweitkonto (Telefon, E-Mail), gegenseitige Einladung, Bestandskunde, bezahlter Auftrag, nur ein Rabatt. Übersicht im Fenster „Preis berechnen“.
- [ ] Stufen und Prämien für Einladungen: wartet auf die Entscheidung von Nik.

## Teil 167 – Steuerangaben und Nachweise der Dolmetscher (PStTG)
- [x] Prüfung nach festen Regeln mit Vorschlag für den Admin, Nachrichten DE/UA/RU, Fristen nach § 23 PStTG, Einbehalt von Auszahlungen, Aufbewahrung nach § 24 PStTG. Formular in Einstellungen → Zahlungsdaten und Steuer.
- [ ] Steuerberater: Meldepflicht und Registrierung beim BZSt (§ 12 PStTG). Export der Jahresmeldung mit Quartalswerten (§ 14 PStTG).

## Teil 168 – Kunden und Dolmetscher getrennt, Bewerbung als Dolmetscher
- [x] Rolle `translator` nur nach Freigabe; Status `none / pending / approved / rejected`, Tabelle `translator_applications`
- [x] Kunden landen nach jeder Anmeldung in „Anfragen“; alle Adressen der Dolmetscher sind für sie gesperrt (`l168Guard`)
- [x] „Dolmetscher werden“ in „Meine Karte“, Seite `#bewerbung` mit Stand, Angaben und Nachweisen; Entscheidung im Admin-Bereich

## Teil 171 – Aufgaben zerlegen (Admin-Bereich)
- [x] Im Plan für heute: Wichtigkeit, Bereich, Schritte, Entwurf DE/UA/RU und fehlende Angaben je Aufgabe, dazu unbeantwortete Nachrichten, Belegwünsche und ein Feld für eingefügten Text. Feste Regeln, keine KI, nichts wird von selbst ausgeführt.

## Teil 189 – Betriebsart „Ich arbeite allein“ / „Marktplatz“, Favoriten, Aktualisieren durch Ziehen
- [x] Ein Schalter `marketplace_enabled` für Leiste, Einwilligung und Weitergabe (App und Bot), Standard: aus
- [x] Favoriten direkt in der Katalogliste, Filter „Nur Favoriten“
- [x] Ziehen zum Aktualisieren, stilles Aktualisieren bei der Rückkehr in die App
- [ ] Betriebsart „Marktplatz“ einschalten, wenn freigegebene Dolmetscher da sind (Nik).

## Teil 179 – Alle Tarife im Profil, Anfrage „Kurz“ oder „Ausführlich“
- [x] Preisliste mit Einheit, zurück zum Profil, Anfrage als Nachricht mit Foto
- [x] PDF als Anhang (Datenschutz 10a ergänzt)

## Teil 178 – Katalog der Dolmetscher für Kunden
- [x] Leiste „Neue · Dolmetscher · Anfragen · Meine Karte“, Katalog mit Suche und Filtern, persönliche Anfrage an die gewählte Person, Einstellungen in „Meine Karte“. Der Gewählte sieht Beschreibung, Adresse und Kontakt erst nach der Übernahme.
- [x] Schalter für den Katalog ersetzt durch die Betriebsart (`marketplace_enabled`, Teil 189).
