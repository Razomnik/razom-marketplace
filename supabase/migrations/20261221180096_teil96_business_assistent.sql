-- RAZOM · Teil 96: KI-Assistent im persönlichen Telegram des Inhabers (Telegram Business, Modus „Entwurf“)
--
-- Der Inhaber verbindet @RazomApp unter Telegram → Einstellungen → Telegram Business → Chatbots. Schreibt ein Kunde ihm privat,
-- erstellt der Bot einen Antwortentwurf (Claude API) und schickt ihn dem Inhaber in den Bot-Chat mit
-- „✅ Senden“ / „✏ Ändern“ / „❌ Nicht antworten“ / „🔕 Nie für diesen Chat“. Ohne Tipp des Inhabers geht nichts an den Kunden.
-- Nur die festgelegte Telegram-ID des Superadmins (admin_bootstrap.pinned_tg_id) darf verbinden; fremde Verbindungen werden ignoriert.
-- Alle Tabellen: nur service_role (Edge Function telegram-bot), keine Politiken. Verlauf 48 Std., Entwürfe 7 Tage.

create table if not exists public.biz_connections (
  id           text primary key,
  owner_tg     bigint not null,
  user_chat_id bigint not null,
  enabled      boolean not null default true,
  can_reply    boolean not null default false,
  updated_at   timestamptz not null default now()
);
alter table public.biz_connections enable row level security;
revoke all on public.biz_connections from anon, authenticated;

create table if not exists public.biz_chats (
  connection_id text not null,
  chat_id       bigint not null,
  messages      jsonb not null default '[]'::jsonb,   -- höchstens 12 Nachrichten (role/content)
  muted         boolean not null default false,       -- „🔕 Nie für diesen Chat“
  updated_at    timestamptz not null default now(),
  primary key (connection_id, chat_id)
);
alter table public.biz_chats enable row level security;
revoke all on public.biz_chats from anon, authenticated;

create table if not exists public.biz_drafts (
  id              uuid primary key default gen_random_uuid(),
  connection_id   text not null,
  chat_id         bigint not null,
  client_name     text not null default '',
  incoming        text not null default '',
  draft           text not null default '',
  status          text not null default 'pending' check (status in ('pending', 'edit', 'sent', 'skipped', 'manual', 'replaced')),
  notify_msg_id   bigint,
  edit_prompt_msg bigint,
  created_at      timestamptz not null default now(),
  decided_at      timestamptz
);
create index if not exists biz_drafts_chat_idx on public.biz_drafts (connection_id, chat_id, status);
alter table public.biz_drafts enable row level security;
revoke all on public.biz_drafts from anon, authenticated;

-- Aufräumen: Verlauf (nicht stummgeschaltet) nach 48 Std. leeren, Entwürfe nach 7 Tagen löschen
do $$
begin
  if exists (select 1 from pg_extension where extname = 'pg_cron') then
    perform cron.schedule('razom-biz-cleanup', '23 * * * *', $job$
      update public.biz_chats set messages = '[]'::jsonb where updated_at < now() - interval '48 hours' and messages <> '[]'::jsonb;
      delete from public.biz_chats where updated_at < now() - interval '30 days' and not muted;
      delete from public.biz_drafts where created_at < now() - interval '7 days';
    $job$);
  end if;
exception when others then raise notice 'RAZOM Teil 96: Zeitplan nicht angelegt (%).', sqlerrm;
end $$;
