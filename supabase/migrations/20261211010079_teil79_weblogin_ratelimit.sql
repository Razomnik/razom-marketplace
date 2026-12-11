-- RAZOM · Teil 79: Anmeldung in der installierten App (außerhalb von Telegram) über @RazomApp
--                  und Begrenzung der Anfragehäufigkeit (Rate Limiting) für die Edge Functions.
--
-- tg_web_logins: einmalige Anmeldeanfrage der Web-App/PWA (gültig 5 Minuten).
--   Die App erhält id + zufälliges Geheimnis (nur der SHA-256-Hash liegt hier). Der Nutzer bestätigt im Bot
--   (/start wl_<id> → Knopf „Ja, ich bin das“); der Bot legt einen Einmal-Token (magiclink token_hash) ab,
--   den nur die App mit dem passenden Geheimnis genau einmal abholen kann (telegram-auth mode web_poll).
-- rate_limits: Zähler je Schlüssel (gehashte IP, Telegram-ID oder Nutzer-ID) und Zeitfenster.
-- Beide Tabellen: RLS an, KEINE Policies → nur service_role (Edge Functions) hat Zugriff.

create table if not exists public.tg_web_logins (
  id uuid primary key default gen_random_uuid(),
  secret_hash text not null,
  created_at timestamptz not null default now(),
  expires_at timestamptz not null default (now() + interval '5 minutes'),
  status text not null default 'pending' check (status in ('pending', 'ready', 'used', 'denied')),
  telegram_id bigint,
  user_id uuid,
  token_hash text,
  device text not null default '',
  decided_at timestamptz
);
alter table public.tg_web_logins enable row level security;
revoke all on public.tg_web_logins from anon, authenticated;
create index if not exists tg_web_logins_created_idx on public.tg_web_logins (created_at);

create table if not exists public.rate_limits (
  k text not null,
  win timestamptz not null,
  n integer not null default 0,
  primary key (k, win)
);
alter table public.rate_limits enable row level security;
revoke all on public.rate_limits from anon, authenticated;

-- true = Anfrage erlaubt, false = Grenze im aktuellen Fenster überschritten
create or replace function public.razom_rate_hit(p_key text, p_limit integer, p_window_s integer)
returns boolean language plpgsql security definer set search_path = public as $$
declare
  w timestamptz := to_timestamp(floor(extract(epoch from now()) / greatest(p_window_s, 1)) * greatest(p_window_s, 1));
  c integer;
begin
  insert into public.rate_limits (k, win, n) values (left(coalesce(p_key, ''), 200), w, 1)
  on conflict (k, win) do update set n = public.rate_limits.n + 1
  returning n into c;
  -- gelegentlich aufräumen (Datensparsamkeit, Art. 5 Abs. 1 lit. e DSGVO)
  if random() < 0.02 then
    delete from public.rate_limits where win < now() - interval '1 day';
    delete from public.tg_web_logins where created_at < now() - interval '1 day';
  end if;
  return c <= p_limit;
end $$;
revoke all on function public.razom_rate_hit(text, integer, integer) from public, anon, authenticated;
grant execute on function public.razom_rate_hit(text, integer, integer) to service_role;
