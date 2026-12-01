-- RAZOM · Teil 65: Auto-Moderation der Nachrichtengruppe und Weitergabe an die Dolmetscher-Gruppe
--   * group_requests: erkannte Übersetzungsanfragen aus der Nachrichtengruppe bzw. aus der App weitergegebene Aufträge
--     (nur Admin lesbar; schreibt die Edge Function telegram-bot mit der Service Role). Löschung nach 30 Tagen.
--   * orders.group_forwarded_at: Auftrag wurde an die Dolmetscher-Gruppe weitergegeben
--   * Gruppen-IDs: platform_settings.news_group_id / translators_group_id (Teil 62)
-- Idempotent.

create table if not exists public.group_requests (
  id               uuid primary key default gen_random_uuid(),
  source           text not null default 'news' check (source in ('news', 'app')),
  source_chat      text default '',
  author_tg_id     bigint,
  author_name      text default '',
  author_username  text default '',
  original_text    text default '' check (char_length(coalesce(original_text, '')) <= 4000),
  parsed           jsonb not null default '{}'::jsonb,
  order_id         text default '',
  announce_chat    text default '',
  announce_msg_id  bigint,
  author_notified  text default '' check (author_notified in ('', 'private', 'group', 'failed')),
  taken_by_tg_id   bigint,
  taken_by_name    text default '',
  taken_at         timestamptz,
  created_at       timestamptz not null default now()
);
create index if not exists group_requests_created on public.group_requests (created_at desc);
alter table public.group_requests enable row level security;
drop policy if exists group_requests_admin on public.group_requests;
create policy group_requests_admin on public.group_requests for select to authenticated using (public.razom_is_admin());
revoke all on public.group_requests from anon;
grant select on public.group_requests to authenticated;

alter table public.orders add column if not exists group_forwarded_at timestamptz;

-- Datensparsamkeit: Anfragen aus der Gruppe nach 30 Tagen löschen
do $$ begin
  if exists (select 1 from pg_extension where extname = 'pg_cron') then
    perform cron.schedule('razom-group-cleanup', '30 3 * * *', $job$ delete from public.group_requests where created_at < now() - interval '30 days'; $job$);
  end if;
exception when others then raise notice 'RAZOM Teil 65: Zeitplan nicht angelegt (%).', sqlerrm;
end $$;

-- Prüfen:
--   select created_at, source, author_name, parsed, taken_by_name from public.group_requests order by created_at desc limit 20;
