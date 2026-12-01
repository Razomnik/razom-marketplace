-- RAZOM · Teil 64: Geburtstagsgutschein – täglich 08:00/09:00 (Berlin) Glückwunsch per @RazomApp und Gutschein
--   * razom_birthday_run(): vergibt platform_settings.birthday_coupon_amount (Standard 20 €) für birthday_coupon_days (30 Tage)
--     an Kunden mit Geburtstag heute (29.02. → 28.02. in Nicht-Schaltjahren), einmal pro Jahr; abgelaufene Gutscheine verfallen.
--     Jede Buchung steht in client_balance_log (kind birthday / birthday_expired). Nur Service Role (Edge Function telegram-bot).
--   * pg_cron 'razom-birthday' 07:00 UTC → telegram-bot ?cron=birthday (Glückwunsch per Telegram)
-- Idempotent.

create or replace function public.razom_birthday_run() returns jsonb
  language plpgsql security definer set search_path = public as $$
declare
  d date := (now() at time zone 'Europe/Berlin')::date;
  amt numeric := coalesce((select birthday_coupon_amount from public.platform_settings limit 1), 20);
  days integer := coalesce((select birthday_coupon_days from public.platform_settings limit 1), 30);
  feb28 boolean := extract(month from d) = 2 and extract(day from d) = 28 and not (extract(year from d)::int % 4 = 0 and (extract(year from d)::int % 100 <> 0 or extract(year from d)::int % 400 = 0));
  res jsonb := '[]'::jsonb; p record; n_exp integer := 0;
begin
  perform set_config('razom.trusted', '1', true);
  -- 1. abgelaufene Gutscheine verfallen lassen
  perform set_config('razom.ledger_kind', 'birthday_expired', true);
  update public.profiles set birthday_coupon_eur = 0 where birthday_coupon_eur > 0 and birthday_coupon_until < d;
  get diagnostics n_exp = row_count;
  -- 2. neue Gutscheine
  perform set_config('razom.ledger_kind', 'birthday', true);
  if amt > 0 then
    for p in
      update public.profiles x set birthday_coupon_eur = amt, birthday_coupon_until = d + days, birthday_coupon_year = extract(year from d)::int
      where x.role = 'client' and x.birth_date is not null and coalesce(x.birthday_coupon_year, 0) <> extract(year from d)::int
        and ((extract(month from x.birth_date) = extract(month from d) and extract(day from x.birth_date) = extract(day from d))
             or (feb28 and extract(month from x.birth_date) = 2 and extract(day from x.birth_date) = 29))
      returning x.id, split_part(coalesce(nullif(x.full_name, ''), ''), ' ', 1) as first_name, x.birthday_coupon_eur, x.birthday_coupon_until
    loop
      res := res || jsonb_build_array(jsonb_build_object('id', p.id, 'name', p.first_name, 'amount', p.birthday_coupon_eur, 'until', p.birthday_coupon_until));
    end loop;
  end if;
  perform set_config('razom.ledger_kind', '', true);
  perform set_config('razom.trusted', '', true);
  return jsonb_build_object('date', d, 'granted', res, 'expired', n_exp);
end $$;
revoke all on function public.razom_birthday_run() from public, anon, authenticated;
grant execute on function public.razom_birthday_run() to service_role;

do $$ begin
  if exists (select 1 from pg_extension where extname = 'pg_cron') and exists (select 1 from pg_extension where extname = 'pg_net') then
    perform cron.schedule('razom-birthday', '0 7 * * *', $job$
      select net.http_post(
        url := c.url || '?cron=birthday',
        headers := jsonb_build_object('Content-Type', 'application/json', 'x-razom-cron', c.secret),
        body := '{}'::jsonb)
      from public.razom_cron_cfg c where c.id = 1 and coalesce(c.url, '') like 'https://%';
    $job$);
  end if;
exception when others then raise notice 'RAZOM Teil 64: Zeitplan nicht angelegt (%).', sqlerrm;
end $$;

-- Prüfen:
--   select jobname, schedule, active from cron.job where jobname = 'razom-birthday';
--   select * from public.client_balance_log where kind like 'birthday%' order by created_at desc limit 20;
