-- Teil 192: Aktivierung des Online-Services – Protokoll der Zustimmungen
--   user_consents: eine Zeile je Zustimmung (nur anfügen). Geschrieben wird ausschließlich über razom_activate(): Konto, Rolle und Zeit setzt der Server.
--   Lesen: eigene Zeilen, Admin alle. Ändern und Löschen: niemand aus der App. Kein User-Agent, keine IP-Adresse (Datenminimierung).
--   Bestehende Nachweise bleiben, wo sie sind: Bedingungen für Dolmetscher (profiles.partner_terms_*), Bestellung (orders.agb_accepted_at,
--   order_consent), Art. 9 (orders.health_consent_at), Kundenkartei (clients.gdpr_consent*).
-- Keine Daten werden gelöscht. Mehrfach ausführbar.
create table if not exists public.user_consents (
  id               bigint generated always as identity primary key,
  user_id          uuid not null references public.profiles(id) on delete cascade,
  consent_type     text not null check (consent_type in ('online_service_activation', 'agb', 'datenschutz', 'electronic_documents')),
  document_version text not null check (document_version ~ '^\d{4}-\d{2}-\d{2}$'),
  document_variant text not null default '' check (document_variant in ('', 'direct', 'market')),   -- AGB: RAZOM als Vertragspartner / Marktplatz (Teil 109)
  role             text not null check (role in ('client', 'translator')),
  language         text not null check (language in ('de', 'uk', 'ru')),
  accepted_at      timestamptz not null default now()
);
create index if not exists user_consents_user on public.user_consents (user_id, consent_type);
alter table public.user_consents enable row level security;
drop policy if exists user_consents_t192_read on public.user_consents;
create policy user_consents_t192_read on public.user_consents for select to authenticated using (user_id = auth.uid() or public.razom_is_admin());
revoke all on public.user_consents from public, anon, authenticated;
grant select on public.user_consents to authenticated;
grant all on public.user_consents to service_role;

-- Wer wird gefragt: off = niemand, new = Konten (und Freigaben als Dolmetscher) ab activation_since, all = auch frühere Konten
alter table public.platform_settings add column if not exists activation_mode text not null default 'new';
alter table public.platform_settings add column if not exists activation_since timestamptz not null default now();
alter table public.platform_settings drop constraint if exists platform_settings_t192_mode;
alter table public.platform_settings add constraint platform_settings_t192_mode check (activation_mode in ('off', 'new', 'all'));

create or replace function public.razom_consent_list(p_uid uuid) returns jsonb
  language sql stable security definer set search_path = public as $$
  select coalesce(jsonb_agg(jsonb_build_object('type', consent_type, 'version', document_version, 'variant', document_variant, 'at', accepted_at) order by id), '[]'::jsonb)
    from public.user_consents where user_id = p_uid $$;
revoke all on function public.razom_consent_list(uuid) from public, anon, authenticated;

create or replace function public.razom_consent_state() returns jsonb
  language plpgsql stable security definer set search_path = public as $$
declare me uuid := auth.uid(); p public.profiles; mode text; since timestamptz; asked boolean;
begin
  select * into p from public.profiles where id = me and erased_at is null;
  if not found then return jsonb_build_object('ok', false, 'reason', 'auth'); end if;
  select activation_mode, activation_since into mode, since from public.platform_settings limit 1;
  asked := p.role in ('client', 'translator') and (mode = 'all' or (mode = 'new' and (p.created_at >= since
    or (p.role = 'translator' and exists (select 1 from public.translator_applications a where a.user_id = me and a.status = 'approved' and a.decided_at >= since)))));
  return jsonb_build_object('ok', true, 'asked', coalesce(asked, false), 'accepted', public.razom_consent_list(me));
end $$;
revoke all on function public.razom_consent_state() from public, anon;
grant execute on function public.razom_consent_state() to authenticated;

-- p: accepted (true), screen / agb / privacy (Fassungen JJJJ-MM-TT), variant (direct | market), language (de | uk | ru)
create or replace function public.razom_activate(p jsonb) returns jsonb
  language plpgsql security definer set search_path = public as $$
declare me uuid := auth.uid(); r text; k text; v text; w text;
  top text := to_char((now() at time zone 'Europe/Berlin')::date + 1, 'YYYY-MM-DD');
begin
  -- Zeilensperre: ein Doppeltipp schreibt nichts doppelt
  select role into r from public.profiles where id = me and erased_at is null for update;
  if not found then return jsonb_build_object('ok', false, 'reason', 'auth'); end if;
  if r not in ('client', 'translator') then return jsonb_build_object('ok', false, 'reason', 'access'); end if;
  if (p -> 'accepted') is distinct from 'true'::jsonb then return jsonb_build_object('ok', false, 'reason', 'consent'); end if;
  if coalesce(p ->> 'language', '') not in ('de', 'uk', 'ru') or coalesce(p ->> 'variant', '') not in ('direct', 'market') then return jsonb_build_object('ok', false, 'reason', 'input'); end if;
  foreach k in array array['screen', 'agb', 'privacy'] loop
    v := coalesce(p ->> k, '');
    if v !~ '^\d{4}-\d{2}-\d{2}$' or v > top then return jsonb_build_object('ok', false, 'reason', 'input'); end if;
  end loop;
  foreach k in array array['online_service_activation', 'agb', 'datenschutz', 'electronic_documents'] loop
    v := case k when 'agb' then p ->> 'agb' when 'datenschutz' then p ->> 'privacy' else p ->> 'screen' end;
    w := case k when 'agb' then p ->> 'variant' else '' end;
    insert into public.user_consents (user_id, consent_type, document_version, document_variant, role, language)
      select me, k, v, w, r, p ->> 'language'
       where not exists (select 1 from public.user_consents c where c.user_id = me and c.consent_type = k and c.document_version = v and c.document_variant = w);
  end loop;
  return jsonb_build_object('ok', true, 'accepted', public.razom_consent_list(me));
end $$;
revoke all on function public.razom_activate(jsonb) from public, anon;
grant execute on function public.razom_activate(jsonb) to authenticated;

-- Löschung nach Art. 17 DSGVO: ohne Personenbezug beweist das Protokoll nichts mehr
create or replace function public.profiles_zz192_consents() returns trigger language plpgsql security definer set search_path = public as $$
begin delete from public.user_consents where user_id = new.id; return null; end $$;
revoke all on function public.profiles_zz192_consents() from public, anon, authenticated;
drop trigger if exists profiles_zz192_consents on public.profiles;
create trigger profiles_zz192_consents after update of erased_at on public.profiles for each row when (new.erased_at is not null and old.erased_at is null) execute function public.profiles_zz192_consents();

-- Auskunft nach Art. 15 DSGVO (Stand Teil 183 + Zustimmungen)
create or replace function public.razom_my_data_export() returns jsonb
  language plpgsql security definer set search_path = public as $$
declare r jsonb := public.razom_my_data_export_t138();
begin
  if not coalesce((r ->> 'ok')::boolean, false) then return r; end if;
  r := jsonb_set(r, '{data,translator_application}', public.razom_rows('translator_applications', 'user_id::text = $1', auth.uid()::text, array['decided_by']));
  r := jsonb_set(r, '{data,preferences}', public.razom_rows('user_preferences', 'user_id::text = $1', auth.uid()::text));   -- Teil 182
  r := jsonb_set(r, '{data,consents}', public.razom_rows('user_consents', 'user_id::text = $1', auth.uid()::text));   -- Teil 192
  return jsonb_set(r, '{data,disputes}', public.razom_my_disputes());
end $$;
revoke all on function public.razom_my_data_export() from public, anon;
grant execute on function public.razom_my_data_export() to authenticated;
