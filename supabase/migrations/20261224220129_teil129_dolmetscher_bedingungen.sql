-- Teil 129: Dolmetscher-Registrierung in zwei Schritten, Bedingungen für Dolmetscher (Nachweis der Zustimmung),
--           Eilaufträge, Telefon / Video zum Festpreis mit einstellbarem Mindestpreis

alter table public.platform_settings add column if not exists remote_min_price numeric default 25;
do $$ begin
  alter table public.platform_settings add constraint platform_settings_remote_min_chk check (remote_min_price is null or remote_min_price between 0 and 500);
exception when duplicate_object then null; end $$;
update public.platform_settings set remote_min_price = 25 where remote_min_price is null;

alter table public.profiles
  add column if not exists accepts_urgent boolean default false,
  add column if not exists remote_available boolean default false,
  add column if not exists remote_price numeric,
  add column if not exists partner_terms_version text,
  add column if not exists partner_terms_accepted_at timestamptz;

-- Zeitpunkt der Zustimmung setzt der Server; zurücknehmen oder zurückdatieren kann sie der Dolmetscher nicht.
-- Preis: nur bei neuer Angabe geprüft, bestehende Preise bleiben, wenn der Mindestpreis steigt.
create or replace function public.profiles_zz129_partner() returns trigger
  language plpgsql security definer set search_path = public as $$
declare mn numeric; free boolean := auth.uid() is null or public.razom_trusted() or public.razom_is_admin(); chg boolean;
begin
  new.accepts_urgent := coalesce(new.accepts_urgent, false);
  new.remote_available := coalesce(new.remote_available, false);
  if new.role is distinct from 'translator' then
    new.accepts_urgent := false; new.remote_available := false; new.remote_price := null;
    if tg_op = 'INSERT' then new.partner_terms_version := null; new.partner_terms_accepted_at := null;
    else new.partner_terms_version := old.partner_terms_version; new.partner_terms_accepted_at := old.partner_terms_accepted_at; end if;
    return new;
  end if;

  if not new.remote_available then new.remote_price := null; end if;
  chg := tg_op = 'INSERT';
  if not chg then chg := new.remote_available is distinct from old.remote_available or new.remote_price is distinct from old.remote_price; end if;
  if new.remote_available and chg then
    select coalesce(max(s.remote_min_price), 25) into mn from public.platform_settings s;
    if new.remote_price is null or not (new.remote_price > 0 and new.remote_price >= mn and new.remote_price <= 999) then
      if tg_op = 'INSERT' then new.remote_available := false; new.remote_price := null;   -- Registrierung nicht scheitern lassen
      else raise exception 'remote_price_min' using errcode = '22023', hint = mn::text; end if;
    else new.remote_price := round(new.remote_price, 2); end if;
  end if;

  if tg_op = 'INSERT' then
    new.partner_terms_version := nullif(left(btrim(coalesce(new.partner_terms_version, '')), 20), '');
    new.partner_terms_accepted_at := case when new.partner_terms_version is not null then now() end;
  elsif not free then
    new.partner_terms_version := nullif(left(btrim(coalesce(new.partner_terms_version, '')), 20), '');
    if new.partner_terms_version is null or new.partner_terms_version is not distinct from old.partner_terms_version then
      new.partner_terms_version := old.partner_terms_version; new.partner_terms_accepted_at := old.partner_terms_accepted_at;
    else new.partner_terms_accepted_at := now(); end if;
  end if;
  return new;
end $$;
revoke all on function public.profiles_zz129_partner() from public, anon, authenticated;
drop trigger if exists profiles_zz129_partner on public.profiles;
create trigger profiles_zz129_partner before insert or update on public.profiles for each row execute function public.profiles_zz129_partner();

-- Katalog: drei unkritische Spalten mehr (sonst wie Teil 75)
create or replace function public.razom_public_translators(p_id uuid default null) returns setof jsonb
  language sql stable security definer set search_path = public as $$
  select (select coalesce(jsonb_object_agg(e.k, e.v), '{}'::jsonb) from jsonb_each(to_jsonb(p)) as e(k, v)
           where e.k in ('id', 'role', 'full_name', 'is_sworn', 'sworn_court', 'is_verified', 'has_tax_number', 'verified_diploma',
                         'avatar_base64', 'languages', 'services', 'city', 'subscription_plan', 'postal_code', 'bundesland',
                         'free_travel_km', 'max_travel_km', 'online_only', 'specializations', 'service_cities', 'custom_tariffs',
                         'is_kleinunternehmer', 'bdue_member', 'bdue_verified', 'hourly_rate', 'km_rate', 'page_rate', 'billing_takt',
                         'availability', 'away_until', 'availability_note', 'sworn_kind', 'sworn_status', 'verified_docs',
                         'bio_de', 'bio_ua', 'bio_ru', 'promo_tagline', 'is_online_radar', 'radar_since', 'suspended',
                         'accepts_urgent', 'remote_available', 'remote_price'))
    from public.profiles p
   where p.role = 'translator' and coalesce(p.is_verified, false)
     and not coalesce((to_jsonb(p) ->> 'suspended')::boolean, false)
     and (p_id is null or p.id = p_id)
   order by p.created_at nulls last
   limit 500;
$$;
revoke all on function public.razom_public_translators(uuid) from public;
grant execute on function public.razom_public_translators(uuid) to anon, authenticated, service_role;
