-- RAZOM · Teil 81: KI-Assistent im privaten Chat von @RazomApp („Schreiben, wie gewohnt“).
-- Kurzer Gesprächsverlauf je Telegram-Nutzer, damit der Assistent Rückfragen versteht, und der Entwurf der Anfrage
-- bis zur Bestätigung per Knopf. Nur service_role (Edge Function telegram-bot); Löschung nach 24 Stunden.
create table if not exists public.bot_ai_chats (
  telegram_id bigint primary key,
  messages jsonb not null default '[]'::jsonb,   -- höchstens 14 Nachrichten (role/content)
  draft jsonb,                                   -- vorbereitete Anfrage (Datum, Uhrzeit, Stelle, Adresse, Zusammenfassung)
  pending boolean not null default false,        -- Anfrage bestätigt, wartet auf geteilte Telefonnummer
  updated_at timestamptz not null default now()
);
alter table public.bot_ai_chats enable row level security;
revoke all on public.bot_ai_chats from anon, authenticated;
-- keine Policies: Zugriff nur mit service_role (umgeht RLS)

-- Aufräumen: Verläufe älter als 24 Stunden (zusätzlich zur gelegentlichen Löschung in der Edge Function)
do $$
begin
  if exists (select 1 from pg_extension where extname = 'pg_cron') then
    perform cron.schedule('razom-bot-ai-cleanup', '17 * * * *', $job$ delete from public.bot_ai_chats where updated_at < now() - interval '24 hours'; $job$);
  end if;
exception when others then raise notice 'RAZOM Teil 81: Zeitplan nicht angelegt (%).', sqlerrm;
end $$;
