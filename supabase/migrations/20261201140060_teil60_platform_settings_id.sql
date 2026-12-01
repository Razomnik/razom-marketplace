-- =====================================================================================
-- Teil 60: platform_settings mit Zahlen-Schlüssel (id integer) – Korrekturen
--   In der Produktivdatenbank existierte platform_settings schon vor Teil 48 mit id integer. Dadurch schlugen fehl:
--     * Speichern aus der App (upsert mit id = 'main'): „invalid input syntax for type integer: "main"“ – behoben in der App (psUpsert)
--     * Serverfunktionen mit „order by (x.id = 'main')“ (razom_fee_pct_order, issue_platform_fee_invoice, plan_usage …):
--       Laufzeitfehler bei jedem Aufruf → hier automatisch auf „x.id::text = 'main'“ umgestellt
--     * Teil 50: Umstellung der alten Provisionssätze 4,78 / 2,9 → 15 / 10 wurde mit zurückgerollt → hier nachgeholt
--   Idempotent; funktioniert mit id text wie mit id integer.
-- =====================================================================================

-- 1. Funktionen mit dem fehlerhaften Vergleich neu anlegen
do $$
declare f record; def text; n int := 0;
begin
  for f in
    select p.oid from pg_proc p join pg_namespace ns on ns.oid = p.pronamespace
    where ns.nspname = 'public' and p.prosrc like '%(x.id = ''main'')%'
  loop
    def := replace(pg_get_functiondef(f.oid), '(x.id = ''main'')', '(x.id::text = ''main'')');
    execute def; n := n + 1;
  end loop;
  raise notice 'Teil 60: % Funktion(en) korrigiert', n;
end $$;

-- 2. Mindestens eine Einstellungszeile (Schlüssel per Standardwert, sonst 'main' bzw. 1)
do $$
begin
  if not exists (select 1 from public.platform_settings) then
    begin
      insert into public.platform_settings default values;
    exception when others then
      begin
        execute 'insert into public.platform_settings (id) values (''main'')';
      exception when others then
        execute 'insert into public.platform_settings (id) values (1)';
      end;
    end;
  end if;
exception when others then raise notice 'Teil 60: Einstellungszeile (%)', sqlerrm;
end $$;

-- 3. Nachholen aus Teil 50: nur die alten Voreinstellungen ersetzen, vom Admin gewählte Werte bleiben
do $$
begin
  update public.platform_settings set commission_basis_pct = 15 where commission_basis_pct = 4.78;
  update public.platform_settings set commission_pro_pct = 10 where commission_pro_pct = 2.9;
exception when others then raise notice 'Teil 60: Provisionssätze (%)', sqlerrm;
end $$;

-- 4. Mini-App-Adresse (Teil 59) – falls noch leer
update public.platform_settings set telegram_webapp_url = 'https://razomnik.github.io/razom-marketplace/'
 where coalesce(telegram_webapp_url, '') = '';
