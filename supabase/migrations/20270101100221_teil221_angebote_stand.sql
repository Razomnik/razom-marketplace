-- =====================================================================================
-- RAZOM · Teil 221: Stand der eigenen Angebote für „Meine Aufträge“ und die Glocke
-- Ist ein Auftrag vergeben oder abgesagt, sieht ein Bieter ihn nicht mehr (RLS). razom_my_offers() sagt ihm nur,
-- was aus seinem eigenen Angebot wurde: wartet, bestätigt, abgelehnt. Dazu Datum, Uhrzeit, Sprache, Art und Ort ohne Straße und PLZ.
-- Nie dabei: Name, Kontakte, Beschreibung, wer den Auftrag bekommen hat. Nur lesen, keine Daten werden geändert. Mehrfach ausführbar.
-- =====================================================================================
create or replace function public.razom_my_offers() returns setof jsonb
  language plpgsql stable security definer set search_path = public as $$
declare f jsonb; o jsonb; me text := auth.uid()::text; st text; why text; at text;
begin
  if me is null then return; end if;
  for f in select to_jsonb(x) from public.offers x where x.translator_id::text = me and coalesce(x.status, '') <> 'zurueckgezogen' order by x.created_at desc nulls last limit 60 loop
    select to_jsonb(x) into o from public.orders x where x.id::text = f ->> 'order_id';
    st := 'wait'; why := ''; at := null;
    if o is null then st := 'no'; why := 'closed';
    elsif o ->> 'status' = 'storniert' then st := 'no'; why := 'cancelled'; at := o ->> 'cancelled_at';
    elsif o ->> 'translator_id' = me or position(me in coalesce((o -> 'assigned_translators')::text, '')) > 0 then st := 'yes'; at := o ->> 'accepted_at';
    elsif nullif(o ->> 'translator_id', '') is not null then st := 'no'; why := 'other'; at := o ->> 'accepted_at';
    elsif public.razom_date(o ->> 'order_date') < (now() at time zone 'Europe/Berlin')::date then st := 'no'; why := 'past'; end if;
    return next jsonb_build_object('id', f ->> 'id', 'order_id', f ->> 'order_id', 'state', st, 'reason', why, 'decided_at', nullif(at, ''),
      'order', case when o is null then null else jsonb_build_object('date', coalesce(o ->> 'order_date', ''), 'time', left(coalesce(o ->> 'event_time', ''), 5), 'language', coalesce(o ->> 'language', ''),
        'service_type', coalesce(o ->> 'service_type', ''), 'city', public.razom_city_public(o ->> 'event_address', o -> 'estimate_breakdown' ->> 'city')) end);
  end loop;
end $$;
revoke all on function public.razom_my_offers() from public, anon;
grant execute on function public.razom_my_offers() to authenticated;

notify pgrst, 'reload schema';
