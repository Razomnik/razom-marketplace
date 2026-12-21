-- RAZOM · Teil 107: letzter Zustand des KI-Assistenten (ok | no_key | auth | billing | model | busy | refusal | error).
-- Liegt in razom_cron_cfg (RLS an, keine Rechte für anon/authenticated) – nur die Edge Function liest und schreibt ihn; keine Chat-Inhalte.
alter table public.razom_cron_cfg add column if not exists ai_state text not null default '';
alter table public.razom_cron_cfg add column if not exists ai_state_at timestamptz;
