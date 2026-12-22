-- RAZOM · Teil 110: Das Unternehmen heißt jetzt „Razom“ (vorher „Razom Hilfe“). Inhaber, Anschrift, USt-IdNr., E-Mail und Domain bleiben.
-- Bereits ausgestellte Rechnungen (invoices.seller) bleiben unverändert (GoBD); neue verwenden den neuen Namen.

update public.platform_settings set legal_name = regexp_replace(legal_name, 'Razom\s+Hilfe', 'Razom', 'gi')
  where legal_name ~* 'Razom\s+Hilfe';

-- Eigenes Profil (Name auf Rechnungen und Auftragsbestätigungen); ein Schutz-Trigger darf die Migration nicht anhalten
do $$ begin
  update public.profiles set full_name = regexp_replace(full_name, 'Razom\s+Hilfe', 'Razom', 'gi'),
                             company_name = regexp_replace(company_name, 'Razom\s+Hilfe', 'Razom', 'gi')
    where role::text in ('admin', 'dolmetscher') and (full_name ~* 'Razom\s+Hilfe' or company_name ~* 'Razom\s+Hilfe');
exception when others then raise warning 'Teil 110: Profilname nicht geändert (%)', sqlerrm;
end $$;

-- DSGVO-Datenkopie: Verantwortlicher steht fest im Funktionstext. create or replace behält Rechte und Eigentümer.
do $$ declare f record; begin
  for f in select p.oid from pg_proc p join pg_namespace n on n.oid = p.pronamespace
           where n.nspname = 'public' and p.prokind = 'f' and p.prosrc like '%Razom Hilfe, Inh.%' loop
    execute replace(pg_get_functiondef(f.oid), 'Razom Hilfe, Inh.', 'Razom, Inh.');
  end loop;
end $$;
