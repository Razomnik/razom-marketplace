-- RAZOM · Teil 216 (2): Bonus des Partnerprogramms auf dem Server.
--   * 5 € für den einladenden Dolmetscher, sobald der erste Auftrag des eingeladenen Dolmetschers erledigt und bezahlt ist; je eingeladener Person genau einmal.
--   * Bisher schrieb der Browser der eingeladenen Person in ein fremdes Profil, das lässt die Datenbank zu Recht nicht zu.
--   * bonus_credits ändert nur noch der Server oder der Admin. Auszahlung gibt es nicht; die Verrechnung mit der Provision folgt getrennt (R-216-1).
--   * Nichts rückwirkend: Wer vor dieser Migration schon einen bezahlten ersten Auftrag hatte, wird mit 0 € vermerkt.
-- Mehrfach ausführbar.

alter table public.profiles add column if not exists bonus_credits numeric default 0;

create table if not exists public.referral_rewards (
  invitee_id uuid primary key references public.profiles(id) on delete cascade,   -- Primärschlüssel = höchstens ein Bonus je Person
  inviter_id uuid not null references public.profiles(id) on delete cascade,
  order_id   text,
  amount_eur numeric not null default 0 check (amount_eur >= 0),
  created_at timestamptz not null default now()
);
create index if not exists referral_rewards_inviter on public.referral_rewards (inviter_id);
alter table public.referral_rewards enable row level security;
revoke all on public.referral_rewards from anon, authenticated;
grant select on public.referral_rewards to authenticated;
drop policy if exists referral_rewards_admin on public.referral_rewards;
create policy referral_rewards_admin on public.referral_rewards for select to authenticated using (public.razom_is_admin());

-- Erledigt und bezahlt? „bezahlt“ mit offener Rechnung, hinterlegtem Geld, Rückzahlung oder offener Beanstandung zählt noch nicht.
create or replace function public.razom_order_settled(j jsonb) returns boolean
  language sql immutable set search_path = public as $$
  select public.razom_order_done(j ->> 'status') and public.razom_num(j ->> 'agreed_price') > 0 and coalesce(j ->> 'dispute_status', '') <> 'open'
     and case coalesce(j ->> 'payment_status', '')
           when 'paid_out' then true when 'invoice_paid' then true
           when 'escrow_held' then false when 'refunded' then false
           when 'invoice_open' then coalesce(j ->> 'pay_mark', '') = 'bezahlt' or j ->> 'paid_confirmed_at' is not null
           else j ->> 'status' = 'bezahlt' or coalesce(j ->> 'pay_mark', '') = 'bezahlt' or j ->> 'paid_confirmed_at' is not null end
$$;
revoke all on function public.razom_order_settled(jsonb) from public, anon, authenticated;

-- Bestand vermerken (läuft vor dem Trigger); die Zahl steht im Protokoll der Migration
do $$
declare n integer;
begin
  if to_regprocedure('public.orders_z216_referral()') is not null then return; end if;
  insert into public.referral_rewards (invitee_id, inviter_id, order_id, amount_eur)
    select p.id, i.id, (select o.id::text from public.orders o where o.translator_id = p.id and public.razom_order_settled(to_jsonb(o)) limit 1), 0
      from public.profiles p join public.profiles i on i.id::text = p.referred_by and i.id <> p.id
     where p.role = 'translator' and i.role = 'translator' and exists (select 1 from public.orders o where o.translator_id = p.id and public.razom_order_settled(to_jsonb(o)))
  on conflict do nothing;
  get diagnostics n = row_count;
  raise notice 'RAZOM 216: fruehere Einladungen ohne Bonus: %', n;
end $$;

create or replace function public.orders_z216_referral() returns trigger
  language plpgsql security definer set search_path = public as $$
declare v_ref uuid; was text := coalesce(current_setting('razom.trusted', true), '');
begin
  if new.translator_id is null or not public.razom_order_done(new.status) then return null; end if;
  if exists (select 1 from public.referral_rewards where invitee_id::text = new.translator_id::text) or not public.razom_order_settled(to_jsonb(new)) then return null; end if;
  select i.id into v_ref from public.profiles p join public.profiles i on i.id::text = p.referred_by and i.id <> p.id
   where p.id::text = new.translator_id::text and p.role = 'translator' and i.role = 'translator' and i.erased_at is null;
  if v_ref is null then return null; end if;
  begin
    insert into public.referral_rewards (invitee_id, inviter_id, order_id, amount_eur) values (new.translator_id, v_ref, new.id::text, 5) on conflict do nothing;
    if found then
      perform set_config('razom.trusted', '1', true);
      update public.profiles set bonus_credits = round(coalesce(bonus_credits, 0)::numeric + 5, 2) where id = v_ref;
      perform set_config('razom.trusted', was, true);
    end if;
  exception when others then   -- der Abschluss des Auftrags darf daran nie scheitern; die nächste Änderung versucht es erneut
    perform set_config('razom.trusted', was, true);
    raise warning 'RAZOM 216: Bonus nicht gebucht (%)', sqlstate;
  end;
  return null;
end $$;
revoke all on function public.orders_z216_referral() from public, anon, authenticated;
drop trigger if exists orders_z216_referral on public.orders;
create trigger orders_z216_referral after insert or update on public.orders for each row execute function public.orders_z216_referral();

-- Niemand schreibt sich selbst einen Bonus
create or replace function public.profiles_zz216_bonus() returns trigger
  language plpgsql security definer set search_path = public as $$
begin
  if auth.uid() is null or public.razom_trusted() or public.razom_is_admin() then return new; end if;
  new.bonus_credits := case when tg_op = 'INSERT' then 0 else old.bonus_credits end;
  return new;
end $$;
revoke all on function public.profiles_zz216_bonus() from public, anon, authenticated;
drop trigger if exists profiles_zz216_bonus on public.profiles;
create trigger profiles_zz216_bonus before insert or update on public.profiles for each row execute function public.profiles_zz216_bonus();

-- Eigene Zahlen für „Partnerprogramm“, ohne Namen und ohne Aufträge anderer
create or replace function public.razom_my_referrals() returns jsonb
  language sql stable security definer set search_path = public as $$
  select case when auth.uid() is null then jsonb_build_object('ok', false, 'reason', 'auth') else jsonb_build_object('ok', true,
    'invited', (select count(*) from public.profiles where referred_by = auth.uid()::text),
    'rewarded', (select count(*) from public.referral_rewards where inviter_id = auth.uid() and amount_eur > 0),
    'bonus', coalesce((select bonus_credits from public.profiles where id = auth.uid()), 0)) end
$$;
revoke all on function public.razom_my_referrals() from public, anon;
grant execute on function public.razom_my_referrals() to authenticated;

notify pgrst, 'reload schema';
