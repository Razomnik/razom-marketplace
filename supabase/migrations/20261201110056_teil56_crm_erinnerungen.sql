-- RAZOM · Teil 56: CRM des Dolmetschers – Erinnerungen 24 Std. / 2 Std. vor dem Termin, Einladungslinks für Stammkunden
--   * public.razom_cron_cfg: URL der Edge Function telegram-bot (trägt die Funktion selbst ein) und ein zufälliges Geheimnis
--   * public.order_reminders: welche Erinnerung an wen gesendet wurde (jede nur einmal)
--   * pg_cron + pg_net: alle 10 Minuten POST <telegram-bot>?cron=reminders (nur wenn beide Erweiterungen verfügbar sind)
--   * profiles.invited_by: Dolmetscher, über dessen persönlichen Link sich ein Auftraggeber registriert hat; RPC my_invited_clients()
-- Idempotent. Schlägt das Anlegen von pg_cron/pg_net fehl, läuft die Migration trotzdem durch (Hinweis im Log).

-- ---------- 1. Konfiguration für den Erinnerungs-Cron (nur Service Role) ----------
create table if not exists public.razom_cron_cfg (
  id          integer primary key default 1 check (id = 1),
  url         text default '',
  secret      text not null default md5(random()::text || clock_timestamp()::text) || md5(random()::text || txid_current()::text),
  updated_at  timestamptz default now()
);
alter table public.razom_cron_cfg enable row level security;
revoke all on public.razom_cron_cfg from anon, authenticated;
insert into public.razom_cron_cfg (id) values (1) on conflict (id) do nothing;

-- ---------- 2. Versandprotokoll der Erinnerungen ----------
create table if not exists public.order_reminders (
  order_id   text not null,
  kind       text not null check (kind in ('24h', '2h')),
  recipient  text not null,
  sent_at    timestamptz not null default now(),
  primary key (order_id, kind, recipient)
);
alter table public.order_reminders enable row level security;
drop policy if exists order_reminders_read on public.order_reminders;
create policy order_reminders_read on public.order_reminders for select to authenticated
  using (recipient = auth.uid()::text or public.razom_is_admin());
revoke all on public.order_reminders from anon;
grant select on public.order_reminders to authenticated;

-- ---------- 3. Zeitplan (pg_cron → pg_net → telegram-bot) ----------
do $$ begin
  create extension if not exists pg_net;
exception when others then raise notice 'RAZOM Teil 56: pg_net nicht verfügbar (%): Erinnerungen bitte im Dashboard unter Database → Extensions aktivieren.', sqlerrm;
end $$;
do $$ begin
  create extension if not exists pg_cron;
exception when others then raise notice 'RAZOM Teil 56: pg_cron nicht verfügbar (%).', sqlerrm;
end $$;
do $$ begin
  if exists (select 1 from pg_extension where extname = 'pg_cron') and exists (select 1 from pg_extension where extname = 'pg_net') then
    perform cron.schedule('razom-reminders', '*/10 * * * *', $job$
      select net.http_post(
        url := c.url || '?cron=reminders',
        headers := jsonb_build_object('Content-Type', 'application/json', 'x-razom-cron', c.secret),
        body := '{}'::jsonb)
      from public.razom_cron_cfg c where c.id = 1 and coalesce(c.url, '') like 'https://%';
    $job$);
  end if;
exception when others then raise notice 'RAZOM Teil 56: Zeitplan nicht angelegt (%).', sqlerrm;
end $$;

-- ---------- 4. Einladungslinks: wer hat den Auftraggeber eingeladen ----------
alter table public.profiles add column if not exists invited_by text default '';

create or replace function public.profiles_teil56_guard() returns trigger
  language plpgsql security definer set search_path = public as $$
begin
  if auth.uid() is null or public.razom_trusted() or public.razom_is_admin() then return new; end if;
  if tg_op = 'UPDATE' then
    -- einmal gesetzt, nicht mehr änderbar (Zuordnung für den Dolmetscher bleibt stabil)
    if coalesce(old.invited_by, '') <> '' then new.invited_by := old.invited_by; end if;
  end if;
  if coalesce(new.invited_by, '') <> '' and (new.role is distinct from 'client'
     or not exists (select 1 from public.profiles t where t.id::text = new.invited_by and t.role = 'translator')) then
    new.invited_by := '';
  end if;
  return new;
end $$;
drop trigger if exists profiles_teil56_guard on public.profiles;
create trigger profiles_teil56_guard before insert or update on public.profiles for each row execute function public.profiles_teil56_guard();

-- Eingeladene Stammkunden des angemeldeten Dolmetschers (nur Vorname und Datum – keine Kontaktdaten)
create or replace function public.my_invited_clients() returns jsonb
  language sql stable security definer set search_path = public as $$
  select coalesce(jsonb_agg(jsonb_build_object('name', split_part(coalesce(nullif(p.company_name, ''), p.full_name, ''), ' ', 1), 'since', p.created_at) order by p.created_at desc), '[]'::jsonb)
  from public.profiles p
  where auth.uid() is not null and p.invited_by = auth.uid()::text and p.role = 'client';
$$;
revoke all on function public.my_invited_clients() from public, anon;
grant execute on function public.my_invited_clients() to authenticated;

-- Prüfen:
--   select jobname, schedule, active from cron.job where jobname = 'razom-reminders';
--   select url <> '' as url_set from public.razom_cron_cfg;
--   select * from public.order_reminders order by sent_at desc limit 20;
