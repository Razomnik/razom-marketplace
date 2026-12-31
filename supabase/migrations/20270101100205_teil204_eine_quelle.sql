-- RAZOM · Teil 204: jede Angabe des Dolmetschers an genau einer Stelle
--   1. translator_billing_profiles.tax_office   Finanzamt (bisher nur auf dem Gerät)
--   2. Name, Anschrift, Telefon, E-Mail         ändert sich das Profil, folgen die Rechnungsdaten, solange dort nichts Eigenes steht
--   3. profiles.hourly_rate / km_rate           führend für Stundensatz und Kilometer; „Leistungen und Preise“ (translator_prices:
--                                               begleitung, fahrt_km) zeigt und ändert denselben Betrag
-- Es wird nichts gelöscht, RLS bleibt unverändert. Mehrfach ausführbar.

do $$
begin
  if to_regclass('public.translator_billing_profiles') is null or to_regclass('public.translator_prices') is null then raise exception 'Teil 204: Teil 140 und 147 fehlen'; end if;
end $$;

-- ---------- 1. Finanzamt ----------
alter table public.translator_billing_profiles add column if not exists tax_office text not null default '';
alter table public.translator_billing_profiles drop constraint if exists tbp_t204_office_ck;
alter table public.translator_billing_profiles add constraint tbp_t204_office_ck check (char_length(tax_office) <= 80);

-- ---------- 2. Kontaktdaten → Rechnungsdaten ----------
create or replace function public.razom_t204_addr(a text) returns text language sql immutable set search_path = public as
$$ select left(btrim(regexp_replace(coalesce(a, ''), '\s*\n\s*', ', ', 'g')), 400) $$;
revoke all on function public.razom_t204_addr(text) from public, anon, authenticated;

-- razom.t140 = 1: die Steuerangaben dürfen dabei nicht zurück ins Profil laufen (sonst kämen sie beim Löschen des Kontos wieder)
create or replace function public.razom_t204_contact() returns trigger
  language plpgsql security definer set search_path = public as $$
declare b public.translator_billing_profiles; n text; a text; ph text; m text; g text := coalesce(current_setting('razom.t140', true), '');
begin
  if new.erased_at is not null then return null; end if;
  select * into b from public.translator_billing_profiles where user_id = new.id;
  if not found then return null; end if;
  n := b.business_name; a := b.address; ph := b.phone; m := b.email;
  if btrim(n) in ('', left(btrim(coalesce(old.full_name, '')), 160)) and not public.razom_blank(new.full_name) then n := left(btrim(new.full_name), 160); end if;
  if public.razom_t204_addr(a) in ('', public.razom_t204_addr(old.address)) and public.razom_t204_addr(new.address) <> '' then a := public.razom_t204_addr(new.address); end if;
  if btrim(ph) in ('', left(btrim(coalesce(old.phone, '')), 40)) and btrim(coalesce(new.phone, '')) <> '' then ph := left(btrim(new.phone), 40); end if;
  if lower(btrim(m)) in ('', lower(btrim(coalesce(old.email, '')))) and btrim(coalesce(new.email, '')) <> '' then m := left(btrim(new.email), 254); end if;
  if (n, a, ph, m) is not distinct from (b.business_name, b.address, b.phone, b.email) then return null; end if;
  perform set_config('razom.t140', '1', true);
  update public.translator_billing_profiles set business_name = n, address = a, phone = ph, email = m where user_id = new.id;
  perform set_config('razom.t140', g, true);
  return null;
end $$;
revoke all on function public.razom_t204_contact() from public, anon, authenticated;
drop trigger if exists profiles_zz204_contact on public.profiles;
create trigger profiles_zz204_contact after update of full_name, address, phone, email on public.profiles for each row
  when (old.full_name is distinct from new.full_name or old.address is distinct from new.address or old.phone is distinct from new.phone or old.email is distinct from new.email)
  execute function public.razom_t204_contact();

-- ---------- 3. Stundensatz und Kilometer ----------
-- Das Standard-Konto von RAZOM rechnet nach der Preisliste (price_list) und ist deshalb nicht gekoppelt.
create or replace function public.razom_t204_linked(p_id uuid) returns boolean
  language sql stable security definer set search_path = public as $$
  select exists (select 1 from public.profiles p where p.id = p_id and p.role = 'translator' and p.erased_at is null)
     and not exists (select 1 from public.platform_settings s where s.default_translator_id = p_id::text)
$$;
revoke all on function public.razom_t204_linked(uuid) from public, anon, authenticated;

-- „Vorgabe nehmen“ (leerer Preis) wird zum Betrag der Preisliste: sonst stünde im Profil weiter der alte
create or replace function public.razom_t204_price_in() returns trigger
  language plpgsql security definer set search_path = public as $$
begin
  if new.price is null and public.razom_t204_linked(new.owner_id) then
    if tg_op = 'INSERT' then
      select case new.price_key when 'begleitung' then p.hourly_rate else p.km_rate end into new.price from public.profiles p where p.id = new.owner_id;
    elsif old.price is not null then
      select l.price into new.price from public.price_list l where l.key = new.price_key;
    end if;
  end if;
  return new;
end $$;
revoke all on function public.razom_t204_price_in() from public, anon, authenticated;
drop trigger if exists translator_prices_a204_in on public.translator_prices;
create trigger translator_prices_a204_in before insert or update on public.translator_prices for each row
  when (new.price_key in ('begleitung', 'fahrt_km')) execute function public.razom_t204_price_in();

create or replace function public.razom_t204_price_out() returns trigger
  language plpgsql security definer set search_path = public as $$
begin
  if new.price is null or not public.razom_t204_linked(new.owner_id) then return null; end if;
  if new.price_key = 'begleitung' then
    update public.profiles set hourly_rate = new.price where id = new.owner_id and hourly_rate is distinct from new.price;
  else
    update public.profiles set km_rate = new.price where id = new.owner_id and km_rate is distinct from new.price;
  end if;
  return null;
end $$;
revoke all on function public.razom_t204_price_out() from public, anon, authenticated;
drop trigger if exists translator_prices_b204_out on public.translator_prices;
create trigger translator_prices_b204_out after insert or update on public.translator_prices for each row
  when (new.price_key in ('begleitung', 'fahrt_km')) execute function public.razom_t204_price_out();

create or replace function public.razom_t204_rate_out() returns trigger
  language plpgsql security definer set search_path = public as $$
begin
  if new.erased_at is not null or not public.razom_t204_linked(new.id) then return null; end if;
  if new.hourly_rate is distinct from old.hourly_rate and new.hourly_rate <= 10000 and exists (select 1 from public.price_list where key = 'begleitung') then
    insert into public.translator_prices as x (owner_id, price_key, price, hidden) values (new.id, 'begleitung', new.hourly_rate, false)
      on conflict (owner_id, price_key) do update set price = excluded.price, updated_at = now() where x.price is distinct from excluded.price;
  end if;
  if new.km_rate is distinct from old.km_rate and new.km_rate is not null and exists (select 1 from public.price_list where key = 'fahrt_km') then
    insert into public.translator_prices as x (owner_id, price_key, price, hidden) values (new.id, 'fahrt_km', new.km_rate, false)
      on conflict (owner_id, price_key) do update set price = excluded.price, updated_at = now() where x.price is distinct from excluded.price;
  end if;
  return null;
end $$;
revoke all on function public.razom_t204_rate_out() from public, anon, authenticated;
drop trigger if exists profiles_zz204_rates on public.profiles;
create trigger profiles_zz204_rates after update of hourly_rate, km_rate on public.profiles for each row
  when (old.hourly_rate is distinct from new.hourly_rate or old.km_rate is distinct from new.km_rate)
  execute function public.razom_t204_rate_out();

-- Bestand: der Wert im Profil gewinnt (ihn sehen Kunden); fehlt er dort, kommt er aus „Leistungen und Preise“
insert into public.translator_prices as x (owner_id, price_key, price, hidden)
  select p.id, v.k, v.r, false from public.profiles p cross join lateral (values ('begleitung', p.hourly_rate), ('fahrt_km', p.km_rate)) v(k, r)
   where v.r between 0 and 10000 and public.razom_t204_linked(p.id) and exists (select 1 from public.price_list l where l.key = v.k) and exists (select 1 from auth.users u where u.id = p.id)
  on conflict (owner_id, price_key) do update set price = excluded.price, updated_at = now() where x.price is distinct from excluded.price;
update public.profiles p set hourly_rate = x.price from public.translator_prices x
 where x.owner_id = p.id and x.price_key = 'begleitung' and x.price is not null and p.hourly_rate is null and public.razom_t204_linked(p.id);
update public.profiles p set km_rate = x.price from public.translator_prices x
 where x.owner_id = p.id and x.price_key = 'fahrt_km' and x.price is not null and p.km_rate is null and public.razom_t204_linked(p.id);
