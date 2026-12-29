-- RAZOM · Teil 171: Aufgaben des Admins – Eingang und Zusatzangaben zum „Plan für heute“ (Teil 165)
--   razom_admin_inbox()  unbeantwortete Kundennachrichten (höchstens 3 Tage alt) und offene Belegwünsche,
--                        dazu je überfälliger Rechnung die letzte Mahnstufe (facts).
-- Nur lesen: nichts wird gespeichert, als gelesen markiert oder verschickt. Einordnung, Schritte und Entwürfe baut die App (l171*), ohne KI.
-- Idempotent: darf mehrfach laufen.
create or replace function public.razom_admin_inbox() returns jsonb
  language plpgsql stable security definer set search_path = public as $$
declare msgs jsonb; docs jsonb; facts jsonb;
begin
  if not public.razom_is_admin() then return jsonb_build_object('ok', false, 'reason', 'admin'); end if;
  -- je Kunde eine Zeile: alles, was seit der letzten Antwort an den Inhaber ging (for_owner), die neuesten Zeilen zuletzt
  select coalesce(jsonb_agg(jsonb_build_object('kind', 'message', 'entity_id', m.client_id, 'client_id', m.client_id, 'name', m.name, 'phone', m.phone, 'email', m.email, 'lang', m.lang,
           'text', m.txt, 'n', m.n, 'urgent', m.urgent, 'order_id', m.order_id, 'at', m.at) order by m.urgent desc, m.at), '[]') into msgs
    from (select t.client_id, t.lang, coalesce(nullif(p.full_name, ''), nullif(p.company_name, ''), '') as name, coalesce(p.phone, '') as phone,
                 case when p.email ~ '\.invalid$' then '' else coalesce(p.email, '') end as email,
                 count(*)::integer as n, bool_or(coalesce(c.urgent, false)) as urgent, min(c.created_at) as at, right(string_agg(c.body, E'\n' order by c.created_at), 1500) as txt,
                 (array_agg(c.order_id order by c.created_at desc) filter (where c.order_id is not null))[1] as order_id
            from public.client_chat_threads t join public.profiles p on p.id = t.client_id
            join public.client_chat c on c.client_id = t.client_id and c.role = 'client' and c.for_owner
                 and c.created_at > greatest(coalesce(t.last_owner_at, '-infinity'), now() - interval '3 days')
           where not public.razom_client_blocked(t.client_id::text) and p.erased_at is null and coalesce(p.full_name, '') not ilike 'Gelöscht%'   -- gelöschte Konten: kein Kontakt mehr
           group by t.client_id, t.lang, p.full_name, p.company_name, p.phone, p.email order by urgent desc, at limit 30) m;
  select coalesce(jsonb_agg(jsonb_build_object('kind', 'document', 'entity_id', r.id, 'client_id', r.profile_id, 'name', r.full_name, 'phone', r.phone, 'email', r.email, 'doc', r.kind,
           'order_id', r.order_id, 'period', r.period, 'text', r.note, 'at', r.created_at) order by r.created_at), '[]') into docs
    from (select q.*, c.full_name, coalesce(nullif(c.phone_norm, ''), c.phone, '') as phone, coalesce(c.email, '') as email
            from public.client_doc_requests q join public.clients c on c.id = q.client_id where q.status = 'offen' and c.erased_at is null and coalesce(c.full_name, '') not ilike 'Gelöscht%' order by q.created_at limit 30) r;
  select coalesce(jsonb_object_agg(k.document_id, jsonb_build_object('level', x.level, 'level_at', (x.created_at at time zone 'Europe/Berlin')::date, 'paid', a.paid_sum)), '{}') into facts
    from public.tasks k join public.order_accounts a on a.order_id = k.order_id and a.document_id = k.document_id
    left join lateral (select r.level, r.created_at from public.invoice_reminders r where r.document_id = k.document_id order by r.created_at desc limit 1) x on true
   where k.owner_id = auth.uid() and a.remaining_sum > 0 and k.due_date < public.invoice_berlin_today();
  return jsonb_build_object('ok', true, 'items', msgs || docs, 'facts', facts);
end $$;
revoke all on function public.razom_admin_inbox() from public, anon;
grant execute on function public.razom_admin_inbox() to authenticated;

notify pgrst, 'reload schema';
