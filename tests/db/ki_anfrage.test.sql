-- RAZOM · Teil 159: Anfrage aus Freitext – Schalter, Einwilligung, Grenzen
\set ON_ERROR_STOP on
create function pg_temp.t(label text, cond boolean) returns void language plpgsql as $$
begin if cond is true then raise notice 'ok   159 %', label; else raise exception 'FAIL 159 %', label; end if; end $$;
create function pg_temp.err(label text, want text, q text) returns void language plpgsql as $$
begin
  begin execute q; exception when others then
    if position(want in sqlerrm) > 0 then raise notice 'ok   159 %', label; return; end if;
    raise exception 'FAIL 159 %: % statt %', label, sqlerrm, want; end;
  raise exception 'FAIL 159 %: kein Fehler', label;
end $$;
grant execute on all functions in schema pg_temp to anon, authenticated;
insert into auth.users (id, email) values ('00000000-0000-0000-0000-000000159001', 'a159@x.de'), ('00000000-0000-0000-0000-000000159002', 'b159@x.de');
select pg_temp.t('nach der Migration ausgeschaltet', (select not enabled and needs_consent from public.ai_tasks where kind = 'intake'));
select pg_temp.t('Tor: aus', public.razom_ai_gate('00000000-0000-0000-0000-000000159001', 'intake', '2026-12-28') = 'off');
select pg_temp.t('unbekannte Aufgabe: aus', public.razom_ai_gate('00000000-0000-0000-0000-000000159001', 'xx', '2026-12-28') = 'off' and not public.razom_ai_take('00000000-0000-0000-0000-000000159001', 'xx', 1));
update public.ai_tasks set enabled = true, day_limit = 2, month_limit = 3 where kind = 'intake';
select pg_temp.t('Tor: Einwilligung fehlt', public.razom_ai_gate('00000000-0000-0000-0000-000000159001', 'intake', '2026-12-28') = 'consent');

set role anon; reset request.jwt.claim.sub;
select pg_temp.err('anon willigt nicht ein', 'permission denied', $q$select public.razom_ai_consent('intake', '2026-12-28')$q$);
set role authenticated; set request.jwt.claim.sub = '00000000-0000-0000-0000-000000159001';
select pg_temp.err('Zähler nur für den Server', 'permission denied', $q$select public.razom_ai_take(auth.uid(), 'intake', -1)$q$);
select pg_temp.err('Tor nur für den Server', 'permission denied', $q$select public.razom_ai_gate(auth.uid(), 'intake', '2026-12-28')$q$);
select pg_temp.err('Einwilligung nur über die Funktion', 'permission denied', $q$insert into public.ai_consents (user_id, kind, version) values (auth.uid(), 'intake', '2026-12-28')$q$);
select pg_temp.t('Kunde willigt ein', public.razom_ai_consent('intake', '2026-12-28'));
select pg_temp.t('sieht seine Einwilligung', (select count(*) = 1 from public.ai_consents));
set request.jwt.claim.sub = '00000000-0000-0000-0000-000000159002';
select pg_temp.t('fremde Einwilligung unsichtbar', (select count(*) = 0 from public.ai_consents));
reset role;
select pg_temp.t('Tor: offen', public.razom_ai_gate('00000000-0000-0000-0000-000000159001', 'intake', '2026-12-28') = 'ok');
select pg_temp.t('Tor: neue Textfassung braucht neue Einwilligung', public.razom_ai_gate('00000000-0000-0000-0000-000000159001', 'intake', '2027-01-01') = 'consent');
set role authenticated; set request.jwt.claim.sub = '00000000-0000-0000-0000-000000159001';
select pg_temp.t('Widerruf', not public.razom_ai_consent('intake', null));
reset role;
select pg_temp.t('Tor: nach Widerruf zu', public.razom_ai_gate('00000000-0000-0000-0000-000000159001', 'intake', '2026-12-28') = 'consent');

select pg_temp.t('1. und 2. Anfrage', public.razom_ai_take('00000000-0000-0000-0000-000000159001', 'intake', 1) and public.razom_ai_take('00000000-0000-0000-0000-000000159001', 'intake', 1));
select pg_temp.t('Tageslimit', not public.razom_ai_take('00000000-0000-0000-0000-000000159001', 'intake', 1));
select public.razom_ai_take('00000000-0000-0000-0000-000000159001', 'intake', -1);
select pg_temp.t('Rückbuchung zählt', public.razom_ai_take('00000000-0000-0000-0000-000000159001', 'intake', 1));
select pg_temp.t('Monatslimit für alle', public.razom_ai_take('00000000-0000-0000-0000-000000159002', 'intake', 1) and not public.razom_ai_take('00000000-0000-0000-0000-000000159002', 'intake', 1));
update public.ai_tasks set enabled = false, day_limit = 5, month_limit = 300 where kind = 'intake';
set role authenticated; set request.jwt.claim.sub = '00000000-0000-0000-0000-000000159001';
update public.ai_tasks set enabled = true;
reset role;
select pg_temp.t('Kunde schaltet nichts ein', (select not enabled from public.ai_tasks where kind = 'intake'));
