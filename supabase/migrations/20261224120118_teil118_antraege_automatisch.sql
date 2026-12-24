-- =====================================================================================
-- RAZOM · Teil 118: Änderungsanträge – der Bot bestätigt sichere selbst, neuer Antrag ersetzt den alten
--   razom_pcr_decide_v: Entscheidung nur für genau den angezeigten Stand (p_ver = created_at in ms). Bisher konnte ein Knopf
--                       unter einer alten Nachricht den inzwischen geänderten neuen Wert bestätigen.
--   p_via = 'auto':     Bot. Name: Regeln in _shared/pcr_rules.ts, höchstens 2 automatische Änderungen in 30 Tagen.
--                       Telefon: nur wenn genau diese Nummer in den letzten 30 Tagen über Telegram bestätigt wurde und
--                       an keiner anderen Kundenkarte steht. Geburtsdatum: nie.
-- Keine neue Tabelle → keine neuen RLS-Politiken nötig. Mehrfach ausführbar (idempotent).
-- =====================================================================================
alter table public.profile_change_requests drop constraint if exists profile_change_requests_decided_via_check;
alter table public.profile_change_requests add constraint profile_change_requests_decided_via_check check (decided_via in ('', 'app', 'telegram', 'auto'));

create or replace function public.request_profile_change(p_field text, p_value text) returns jsonb
  language plpgsql security definer set search_path = public as $$
declare c public.clients; v text := trim(coalesce(p_value, '')); old text; rid uuid; d date;
begin
  if auth.uid() is null then return jsonb_build_object('ok', false, 'reason', 'auth'); end if;
  select * into c from public.clients where profile_id = auth.uid();
  if not found then return jsonb_build_object('ok', false, 'reason', 'no_card'); end if;
  if p_field = 'full_name' then
    v := regexp_replace(v, '\s+', ' ', 'g');
    if char_length(v) < 2 or char_length(v) > 120 or v ~ '[<>{}\[\]\\]' then return jsonb_build_object('ok', false, 'reason', 'invalid'); end if;
    old := c.full_name;
  elsif p_field = 'phone' then
    v := public.razom_phone_norm(v);
    if v = '' then return jsonb_build_object('ok', false, 'reason', 'invalid'); end if;
    old := coalesce(nullif(c.phone_norm, ''), c.phone);
  elsif p_field = 'birth_date' then
    begin d := v::date; exception when others then return jsonb_build_object('ok', false, 'reason', 'birth_date'); end;
    if d < date '1900-01-01' or d > (now() at time zone 'Europe/Berlin')::date then return jsonb_build_object('ok', false, 'reason', 'birth_date'); end if;
    v := to_char(d, 'YYYY-MM-DD'); old := coalesce(to_char(c.birth_date, 'YYYY-MM-DD'), '');
  else return jsonb_build_object('ok', false, 'reason', 'field'); end if;
  if v = old then return jsonb_build_object('ok', false, 'reason', 'same'); end if;
  -- Teil 118: derselbe Wunsch noch einmal → derselbe Antrag; anderer Wert → ersetzt den alten (admin_msgs bleibt, der Bot räumt die alten Nachrichten weg)
  select id into rid from public.profile_change_requests where client_id = c.id and field_name = p_field and status = 'pending' and new_value = v;
  if rid is not null then return jsonb_build_object('ok', true, 'id', rid, 'value', v); end if;
  update public.profile_change_requests set new_value = v, old_value = old, created_at = clock_timestamp()
   where client_id = c.id and field_name = p_field and status = 'pending' returning id into rid;
  if rid is null then
    insert into public.profile_change_requests (client_id, profile_id, field_name, old_value, new_value) values (c.id, auth.uid(), p_field, old, v) returning id into rid;
  end if;
  return jsonb_build_object('ok', true, 'id', rid, 'value', v);
end $$;
revoke all on function public.request_profile_change(text, text) from public, anon;
grant execute on function public.request_profile_change(text, text) to authenticated;

create or replace function public.razom_pcr_decide(p_id uuid, p_approve boolean, p_actor uuid, p_via text) returns jsonb
  language plpgsql security definer set search_path = public as $$
declare r public.profile_change_requests; c public.clients;
begin
  select * into r from public.profile_change_requests where id = p_id for update;
  if not found then return jsonb_build_object('ok', false, 'reason', 'not_found'); end if;
  if r.status <> 'pending' then return jsonb_build_object('ok', false, 'reason', 'decided', 'status', r.status); end if;
  update public.profile_change_requests set status = case when p_approve then 'approved' else 'rejected' end, decided_at = now(), decided_by = p_actor,
         decided_via = case when p_via in ('app', 'telegram', 'auto') then p_via else '' end
   where id = p_id;
  if p_approve then
    if r.field_name = 'full_name' then update public.clients set full_name = r.new_value where id = r.client_id;
    elsif r.field_name = 'birth_date' then update public.clients set birth_date = r.new_value::date where id = r.client_id;
    else
      update public.clients set phone = r.new_value where id = r.client_id;
      perform set_config('razom.trusted', '1', true);
      update public.profiles set phone_verified = true where id = (select profile_id from public.clients where id = r.client_id);
      perform set_config('razom.trusted', '', true);
    end if;
  end if;
  select * into c from public.clients where id = r.client_id;
  return jsonb_build_object('ok', true, 'status', case when p_approve then 'approved' else 'rejected' end, 'field', r.field_name, 'new_value', r.new_value,
                            'old_value', r.old_value, 'profile_id', c.profile_id, 'client_id', c.id, 'name', c.full_name, 'admin_msgs', r.admin_msgs);
end $$;
revoke all on function public.razom_pcr_decide(uuid, boolean, uuid, text) from public, anon, authenticated;
grant execute on function public.razom_pcr_decide(uuid, boolean, uuid, text) to service_role;

create or replace function public.razom_pcr_decide_v(p_id uuid, p_ver bigint, p_approve boolean, p_actor uuid, p_via text) returns jsonb
  language plpgsql security definer set search_path = public as $$
declare r public.profile_change_requests; c public.clients;
begin
  select * into r from public.profile_change_requests where id = p_id for update;
  if not found then return jsonb_build_object('ok', false, 'reason', 'not_found'); end if;
  if r.status <> 'pending' then return jsonb_build_object('ok', false, 'reason', 'decided', 'status', r.status); end if;
  if p_ver is distinct from floor(extract(epoch from r.created_at) * 1000)::bigint then
    return jsonb_build_object('ok', false, 'reason', 'stale', 'profile_id', r.profile_id);
  end if;
  if p_via = 'auto' then
    select * into c from public.clients where id = r.client_id;
    if not p_approve or r.field_name not in ('full_name', 'phone') then return jsonb_build_object('ok', false, 'reason', 'field'); end if;
    if c.is_blocked then return jsonb_build_object('ok', false, 'reason', 'blocked'); end if;
    if r.field_name = 'phone' then
      if exists (select 1 from public.clients x where x.id <> c.id and x.phone_norm = r.new_value) then return jsonb_build_object('ok', false, 'reason', 'phone_taken'); end if;
      if not exists (select 1 from public.telegram_links l join public.telegram_phone_verifications v on v.telegram_id = l.telegram_id
                      where l.user_id = r.profile_id and v.phone = r.new_value and v.verified_at > now() - interval '30 days') then
        return jsonb_build_object('ok', false, 'reason', 'unverified');
      end if;
    elsif (select count(*) from public.profile_change_requests q where q.client_id = r.client_id and q.field_name = 'full_name' and q.decided_via = 'auto'
             and q.decided_at > now() - interval '30 days') >= 2 then
      return jsonb_build_object('ok', false, 'reason', 'limit');
    end if;
  end if;
  return public.razom_pcr_decide(p_id, p_approve, p_actor, p_via);
end $$;
revoke all on function public.razom_pcr_decide_v(uuid, bigint, boolean, uuid, text) from public, anon, authenticated;
grant execute on function public.razom_pcr_decide_v(uuid, bigint, boolean, uuid, text) to service_role;

-- Admin-App ohne Bot; ältere, noch offene App-Fenster rufen ohne p_ver auf
drop function if exists public.pcr_decide(uuid, boolean);
create or replace function public.pcr_decide(p_id uuid, p_approve boolean, p_ver bigint default null) returns jsonb
  language plpgsql security definer set search_path = public as $$
begin
  if not public.razom_is_admin() then return jsonb_build_object('ok', false, 'reason', 'admin'); end if;
  if p_ver is null then return public.razom_pcr_decide(p_id, p_approve, auth.uid(), 'app'); end if;
  return public.razom_pcr_decide_v(p_id, p_ver, p_approve, auth.uid(), 'app');
end $$;
revoke all on function public.pcr_decide(uuid, boolean, bigint) from public, anon;
grant execute on function public.pcr_decide(uuid, boolean, bigint) to authenticated;
