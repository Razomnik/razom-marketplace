-- RAZOM · Teil 61: Betreiberangaben (Impressum / Verkäufer der RZP-Provisionsrechnungen)
-- Füllt platform_settings.legal_* nur, wenn dort noch nichts oder ein Platzhalter ([…]) steht.
-- Idempotent; vom Admin bewusst eingetragene Werte bleiben unverändert.
update public.platform_settings set legal_name = 'Razom Hilfe, Inh. Mykola Fedorinskyi'
  where coalesce(legal_name, '') = '' or legal_name ~ '[\[\]]';
update public.platform_settings set legal_addr = 'Solitudestraße 59, 71638 Ludwigsburg'
  where coalesce(legal_addr, '') = '' or legal_addr ~ '[\[\]]';
update public.platform_settings set legal_vat = 'DE455689406'
  where coalesce(legal_vat, '') = '' or legal_vat ~ '[\[\]]';
update public.platform_settings set legal_email = 'info@razomhilfe.de'
  where coalesce(legal_email, '') = '' or legal_email ~ '[\[\]]';
