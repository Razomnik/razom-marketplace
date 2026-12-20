-- RAZOM · Teil 95: Alte Kunden in die App holen + Bewertung nach dem Termin
--
--   1. Einladen: Kunden, die bisher privat oder in der Gruppe geschrieben haben (Karte ohne App-Konto), lädt der Admin
--      aus der Kundenkartei per WhatsApp / SMS / Telegram ein. Die App merkt sich nur, WANN eingeladen wurde
--      (clients.app_invited_at, app_invite_count) – der Text geht vom Telefon des Admins, nicht vom Server.
--      Die Verknüpfung passiert wie bisher automatisch über die Telegram-bestätigte Nummer (Teil 87, nur mit Einwilligung).
--   2. Bewertung: Nach einem durchgeführten Termin (status 'abgeschlossen') fragt der Bot den Kunden einmal nach
--      1–5 Sternen und optional nach einem kurzen Kommentar. Auch in der App unter „Anfragen“ möglich.
--      Tabelle order_feedback: nur der Kunde (eigene Zeilen, per RPC) und der Admin lesen; schreiben nur RPC / service_role.
--      Rechtsgrundlage: Art. 6 Abs. 1 lit. f DSGVO (Qualitätssicherung), freiwillig; Kommentar wird bei Kontolöschung geleert.

-- ---------- 1. Einladen ----------
alter table public.clients add column if not exists app_invited_at timestamptz;
alter table public.clients add column if not exists app_invite_count integer not null default 0;

create or replace function public.crm_client_invited(p_client uuid) returns jsonb
  language plpgsql security definer set search_path = public as $$
declare n integer;
begin
  if not public.razom_is_admin() then return jsonb_build_object('ok', false, 'reason', 'admin'); end if;
  update public.clients set app_invited_at = now(), app_invite_count = coalesce(app_invite_count, 0) + 1
   where id = p_client and erased_at is null
   returning app_invite_count into n;
  if not found then return jsonb_build_object('ok', false, 'reason', 'not_found'); end if;
  return jsonb_build_object('ok', true, 'at', now(), 'count', n);
end $$;
revoke all on function public.crm_client_invited(uuid) from public, anon;
grant execute on function public.crm_client_invited(uuid) to authenticated;

-- Liste für die Kartei: wann eingeladen (crm_clients bleibt unverändert)
create or replace function public.crm_invite_marks() returns jsonb
  language plpgsql stable security definer set search_path = public as $$
begin
  if not public.razom_is_admin() then return '[]'::jsonb; end if;
  return coalesce((select jsonb_agg(jsonb_build_object('id', id, 'at', app_invited_at, 'n', app_invite_count))
                     from public.clients where app_invited_at is not null and erased_at is null), '[]'::jsonb);
end $$;
revoke all on function public.crm_invite_marks() from public, anon;
grant execute on function public.crm_invite_marks() to authenticated;

-- ---------- 2. Bewertung nach dem Termin ----------
create table if not exists public.order_feedback (
  order_id        text primary key,
  client_id       uuid not null,
  rating          smallint check (rating between 1 and 5),
  comment         text not null default '' check (char_length(comment) <= 1000),
  via             text not null default '' check (via in ('', 'telegram', 'app')),
  asked_at        timestamptz not null default now(),
  ask_chat        bigint,
  ask_msg         bigint,
  reply_msg       bigint,
  rated_at        timestamptz,
  notified_rating smallint,
  notified_comment text not null default ''
);
create index if not exists order_feedback_client_idx on public.order_feedback (client_id, asked_at desc);
alter table public.order_feedback enable row level security;
drop policy if exists order_feedback_read on public.order_feedback;
create policy order_feedback_read on public.order_feedback for select to authenticated
  using (client_id = auth.uid() or public.razom_is_admin());
revoke all on public.order_feedback from anon;
revoke insert, update, delete on public.order_feedback from authenticated;

-- Kunde bewertet in der App (nur eigener, durchgeführter Auftrag)
create or replace function public.my_order_feedback(p_order text, p_rating integer, p_comment text default '') returns jsonb
  language plpgsql security definer set search_path = public as $$
declare o record; c text := left(btrim(coalesce(p_comment, '')), 1000);
begin
  if auth.uid() is null then return jsonb_build_object('ok', false, 'reason', 'auth'); end if;
  if p_rating is null or p_rating < 1 or p_rating > 5 then return jsonb_build_object('ok', false, 'reason', 'rating'); end if;
  select id, client_id, status into o from public.orders where id::text = p_order;
  if not found or o.client_id is distinct from auth.uid() then return jsonb_build_object('ok', false, 'reason', 'not_found'); end if;
  if coalesce(o.status, '') not in ('abgeschlossen', 'bezahlt') then return jsonb_build_object('ok', false, 'reason', 'state'); end if;
  insert into public.order_feedback (order_id, client_id, rating, comment, via, rated_at)
  values (o.id::text, auth.uid(), p_rating, c, 'app', now())
  on conflict (order_id) do update set rating = excluded.rating,
    comment = case when excluded.comment <> '' then excluded.comment else public.order_feedback.comment end,
    via = 'app', rated_at = now();
  return jsonb_build_object('ok', true);
end $$;
revoke all on function public.my_order_feedback(text, integer, text) from public, anon;
grant execute on function public.my_order_feedback(text, integer, text) to authenticated;

create or replace function public.my_feedbacks() returns jsonb
  language sql stable security definer set search_path = public as $$
  select coalesce(jsonb_agg(jsonb_build_object('order_id', order_id, 'rating', rating, 'comment', comment) order by asked_at desc), '[]'::jsonb)
    from public.order_feedback where client_id = auth.uid();
$$;
revoke all on function public.my_feedbacks() from public, anon;
grant execute on function public.my_feedbacks() to authenticated;

-- Admin: letzte Bewertungen (mit Kundenname und Termin)
create or replace function public.crm_feedback_list(p_limit integer default 200) returns jsonb
  language plpgsql stable security definer set search_path = public as $$
begin
  if not public.razom_is_admin() then return '[]'::jsonb; end if;
  return coalesce((select jsonb_agg(x order by x->>'rated_at' desc nulls last) from (
    select jsonb_build_object('order_id', f.order_id, 'rating', f.rating, 'comment', f.comment, 'via', f.via,
             'rated_at', f.rated_at, 'asked_at', f.asked_at, 'client_name', coalesce(o.client_name, ''),
             'order_date', coalesce(o.order_date, '')) as x
      from public.order_feedback f left join public.orders o on o.id::text = f.order_id
     where f.rating is not null
     order by f.rated_at desc nulls last limit greatest(1, least(coalesce(p_limit, 200), 500))) s), '[]'::jsonb);
end $$;
revoke all on function public.crm_feedback_list(integer) from public, anon;
grant execute on function public.crm_feedback_list(integer) to authenticated;

-- Kontolöschung (Teil 82: profiles.erased_at) → Kommentare leeren, Sterne bleiben anonym für die Statistik
create or replace function public.razom_t95_feedback_erase() returns trigger
  language plpgsql security definer set search_path = public as $$
begin
  if new.erased_at is not null and old.erased_at is null then
    update public.order_feedback set comment = '', notified_comment = '' where client_id = new.id;
  end if;
  return new;
end $$;
drop trigger if exists profiles_t95_feedback_erase on public.profiles;
create trigger profiles_t95_feedback_erase after update of erased_at on public.profiles
  for each row execute function public.razom_t95_feedback_erase();
