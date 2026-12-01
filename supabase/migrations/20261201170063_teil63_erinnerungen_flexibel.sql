-- RAZOM · Teil 63: Flexible Termin-Erinnerungen für Auftraggeber (1 Woche, 24 Std., 2 Std., 1 Std.)
--   * orders.reminder_offsets: vom Kunden gewählte Zeitpunkte (Standard 24h + 2h wie bisher)
--   * order_reminders.kind: zusätzlich '1w' und '1h'
--   * Der Zeitplan 'razom-reminders' (Teil 56, alle 10 Minuten) bleibt; telegram-bot wertet die Auswahl aus.
-- Idempotent.

alter table public.orders add column if not exists reminder_offsets text[] not null default array['24h', '2h']::text[];
do $$ begin
  alter table public.orders add constraint orders_teil63_offsets_chk check (reminder_offsets <@ array['1w', '24h', '2h', '1h']::text[]);
exception when duplicate_object then null; end $$;

do $$
declare c text;
begin
  for c in select conname from pg_constraint where conrelid = 'public.order_reminders'::regclass and contype = 'c' and pg_get_constraintdef(oid) ilike '%kind%' loop
    execute format('alter table public.order_reminders drop constraint %I', c);
  end loop;
  alter table public.order_reminders add constraint order_reminders_kind_chk check (kind in ('1w', '24h', '2h', '1h'));
exception when duplicate_object then null;
end $$;

-- Prüfen:
--   select id, order_date, event_time, reminder_offsets from public.orders where status = 'angenommen' order by order_date limit 20;
--   select * from public.order_reminders order by sent_at desc limit 20;
