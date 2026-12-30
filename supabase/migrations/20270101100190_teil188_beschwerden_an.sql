-- RAZOM · Teil 188: „Beschwerden und Streitfälle“ einschalten (Datenschutz 10ad, 10ac, 10u von Nik am 30.12.2026 freigegeben)
-- Nur zwei Schalter; jederzeit wieder aus unter Einstellungen → Plattform. rescue_notify bleibt aus.
update public.platform_settings set disputes_on = true, leak_flags_on = true where disputes_on is distinct from true or leak_flags_on is distinct from true;
