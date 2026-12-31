-- RAZOM · Teil 195: Timer mit Ortsabgleich einschalten (Datenschutz 10ag von Nik am 31.12.2026 freigegeben)
-- Nur ein Schalter; jederzeit wieder aus unter Einstellungen → Plattform. Dolmetscher müssen den smarten Timer zusätzlich selbst einschalten.
update public.platform_settings set geo_timer_on = true where geo_timer_on is distinct from true;
