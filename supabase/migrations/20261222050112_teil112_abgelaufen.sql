-- RAZOM · Teil 112: Abgelaufene Anfragen.
--   Termin vorbei und niemand hat übernommen → status 'storniert' mit festem Grund; die App zeigt dafür „Abgelaufen – nicht übernommen“.
--   Eine Absage durch den Kunden behält ihren eigenen Grund und bleibt „Storniert“.
--   „So bald wie möglich“ (Datum = Tag der Anfrage) und schriftliche Aufträge (Datum = Frist): erst 7 Tage danach.
--   Bestätigte Termine bleiben unverändert; bereits bezahlte Anfragen auch.
--   Fand der Termin doch statt, setzt der Admin ihn über crm_order_done auf „Abgeschlossen“.
alter table public.orders add column if not exists cancelled_at timestamptz;
alter table public.orders add column if not exists cancel_reason text;
alter table public.orders add column if not exists cancel_note text;
alter table public.orders add column if not exists service_type text;

create or replace function public.razom_orders_expire() returns integer
  language plpgsql security definer set search_path = public as $$
declare d date := (now() at time zone 'Europe/Berlin')::date; n integer;
begin
  perform set_config('razom.trusted', '1', true);
  update public.orders o set status = 'storniert', cancelled_at = now(), cancel_reason = 'Termin verstrichen, nicht übernommen'
   where o.status = 'offen' and o.order_date is not null
     and coalesce(o.payment_status, '') not in ('escrow_held', 'paid_out', 'invoice_open', 'invoice_paid')
     and left(o.order_date::text, 10) < to_char(d - case
           when coalesce(o.service_type, '') like 'written%' or o.description ~* '(so bald wie möglich|как можно скорее|якнайшвидше)' then 7 else 0 end, 'YYYY-MM-DD');
  get diagnostics n = row_count;
  perform set_config('razom.trusted', '', true);
  return n;
end $$;
revoke all on function public.razom_orders_expire() from public, anon, authenticated;
grant execute on function public.razom_orders_expire() to service_role;

create or replace function public.crm_order_done(p_order text) returns jsonb
  language plpgsql security definer set search_path = public as $$
declare st text; why text;
begin
  if not public.razom_is_admin() then return jsonb_build_object('ok', false, 'reason', 'admin'); end if;
  select status, cancel_reason into st, why from public.orders where id::text = p_order for update;
  if not found then return jsonb_build_object('ok', false, 'reason', 'not_found'); end if;
  if coalesce(st, '') = 'abgeschlossen' then return jsonb_build_object('ok', true, 'already', true); end if;
  if coalesce(st, '') <> 'angenommen' and not (coalesce(st, '') = 'storniert' and coalesce(why, '') = 'Termin verstrichen, nicht übernommen') then
    return jsonb_build_object('ok', false, 'reason', 'state');
  end if;
  perform set_config('razom.trusted', '1', true);
  update public.orders set status = 'abgeschlossen', completed_at = now(), cancelled_at = null, cancel_reason = null where id::text = p_order;
  perform set_config('razom.trusted', '', true);
  return jsonb_build_object('ok', true, 'completed_at', now());
end $$;
revoke all on function public.crm_order_done(text) from public, anon;
grant execute on function public.crm_order_done(text) to authenticated;

-- stündlich, damit es in Sommer- und Winterzeit kurz nach Mitternacht greift; Altbestand gleich jetzt
do $$ begin
  if exists (select 1 from pg_extension where extname = 'pg_cron') then
    perform cron.schedule('razom-orders-expire', '4 * * * *', $job$ select public.razom_orders_expire(); $job$);
  end if;
exception when others then raise notice 'RAZOM Teil 112: Zeitplan nicht angelegt (%).', sqlerrm;
end $$;
do $$ begin
  raise notice 'RAZOM Teil 112: % abgelaufene Anfragen geschlossen.', public.razom_orders_expire();
exception when others then raise warning 'RAZOM Teil 112: Altbestand nicht geschlossen (%).', sqlerrm;
end $$;
