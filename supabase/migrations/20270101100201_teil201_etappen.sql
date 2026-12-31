-- =====================================================================================
-- RAZOM · Teil 201: Etappen und Aufgaben für den Admin-Bereich („Weg zum Ziel“)
--   roadmap_stages / roadmap_tasks: lesen darf nur der Admin (RLS), geschrieben wird nur über die Funktionen hier.
--   Die Tabellen bleiben nach der Migration leer: Inhalte trägt der Admin in der App ein (razom_roadmap_fill), sie stehen nicht im Repository.
--   Zahlen: razom_analytics (Teil 83/145) und razom_ws_overview („Zahlungen“, Teil 150), keine zweite Berechnung.
-- Es werden keine Daten gelöscht. Mehrfach ausführbar.
-- =====================================================================================
create table if not exists public.roadmap_stages (
  id                  uuid primary key default gen_random_uuid(),
  order_index         integer not null unique check (order_index between 1 and 5),
  title               text not null check (length(btrim(title)) between 1 and 200),
  description         text not null default '' check (length(description) <= 2000),
  target_metric_label text not null default '' check (length(target_metric_label) <= 200),
  target_metric_value text not null default '' check (length(target_metric_value) <= 200),
  status              text not null default 'locked' check (status in ('locked', 'active', 'completed')),
  unlocked_at         timestamptz,
  completed_at        timestamptz
);
create table if not exists public.roadmap_tasks (
  id           uuid primary key default gen_random_uuid(),
  stage_id     uuid not null references public.roadmap_stages (id) on delete cascade,
  order_index  integer not null,
  title        text not null check (length(btrim(title)) between 1 and 300),
  category     text not null check (category in ('product', 'legal', 'accounting', 'growth', 'team', 'tax')),
  owner_role   text not null default 'owner' check (owner_role in ('owner', 'security', 'accounting', 'client_care', 'translator_ops', 'authorities')),
  is_done      boolean not null default false,
  is_required  boolean not null default true,
  is_custom    boolean not null default false,
  due_date     date,
  notes        text not null default '' check (length(notes) <= 2000),
  evidence_url text check (evidence_url is null or (evidence_url ~ '^https://[^\s<>"]+$' and length(evidence_url) <= 1000)),
  completed_at timestamptz,
  -- Recht und Steuern: erledigt nur mit Notiz oder Link (wer hat es bestätigt?)
  constraint roadmap_tasks_proof check (not is_done or category not in ('legal', 'tax') or btrim(notes) <> '' or evidence_url is not null)
);
comment on column public.roadmap_tasks.is_custom is 'vom Admin selbst angelegt; nur solche Aufgaben lassen sich löschen';
create index if not exists roadmap_tasks_t201_stage on public.roadmap_tasks (stage_id, order_index);

alter table public.roadmap_stages enable row level security;
alter table public.roadmap_tasks enable row level security;
revoke all on public.roadmap_stages, public.roadmap_tasks from public, anon, authenticated;
grant select on public.roadmap_stages, public.roadmap_tasks to authenticated;
grant all on public.roadmap_stages, public.roadmap_tasks to service_role;
drop policy if exists roadmap_stages_admin on public.roadmap_stages;
create policy roadmap_stages_admin on public.roadmap_stages for select to authenticated using (public.razom_is_admin());
drop policy if exists roadmap_tasks_admin on public.roadmap_tasks;
create policy roadmap_tasks_admin on public.roadmap_tasks for select to authenticated using (public.razom_is_admin());

-- ---------- Lesen: Etappen mit Aufgaben ----------
create or replace function public.razom_roadmap() returns jsonb
  language plpgsql stable security definer set search_path = public as $$
begin
  if not public.razom_is_admin() then return jsonb_build_object('ok', false, 'reason', 'admin'); end if;
  return jsonb_build_object('ok', true, 'today', public.razom_berlin_today(), 'stages', coalesce((select jsonb_agg(to_jsonb(s) || jsonb_build_object('tasks',
      coalesce((select jsonb_agg(to_jsonb(k) - 'stage_id' order by k.order_index, k.id) from public.roadmap_tasks k where k.stage_id = s.id), '[]'::jsonb)) order by s.order_index)
    from public.roadmap_stages s), '[]'::jsonb));
end $$;

-- ---------- Zahlen des laufenden Monats (Berlin) ----------
create or replace function public.razom_roadmap_metrics() returns jsonb
  language plpgsql stable security definer set search_path = public as $$
declare a jsonb; o jsonb; m timestamptz := date_trunc('month', now() at time zone 'Europe/Berlin') at time zone 'Europe/Berlin';
begin
  if not public.razom_is_admin() then return jsonb_build_object('ok', false, 'reason', 'admin'); end if;
  a := public.razom_analytics(m, now() + interval '1 second');
  select jsonb_build_object('eur', coalesce(sum((x ->> 'remaining')::numeric + coalesce((x ->> 'fees')::numeric, 0)), 0), 'n', count(*)) into o
    from jsonb_array_elements(coalesce(public.razom_ws_overview() -> 'tasks', '[]'::jsonb)) x
   where not coalesce((x ->> 'cancelled')::boolean, false) and (x ->> 'remaining')::numeric > 0;   -- wie l150Open in der App
  return jsonb_build_object('ok', true, 'month', to_char(m at time zone 'Europe/Berlin', 'YYYY-MM'),
    'translators', (select count(*) from public.profiles p where p.role = 'translator' and p.is_verified and not coalesce(p.suspended, false) and p.erased_at is null),
    'orders', (a ->> 'orders')::integer - (a ->> 'orders_storno')::integer, 'revenue', (a ->> 'revenue')::numeric, 'open_eur', o -> 'eur', 'open_n', o -> 'n');
end $$;

-- ---------- Aufgabe anlegen oder ändern: {id | stage_id, title, category, owner_role, is_required, is_done, due_date, notes, evidence_url}; fehlende Felder bleiben ----------
create or replace function public.razom_roadmap_task(p jsonb) returns jsonb
  language plpgsql security definer set search_path = public as $$
declare k public.roadmap_tasks; s public.roadmap_stages;
begin
  if not public.razom_is_admin() then return jsonb_build_object('ok', false, 'reason', 'admin'); end if;
  if nullif(p ->> 'id', '') is not null then
    select * into k from public.roadmap_tasks where id = (p ->> 'id')::uuid for update;
    if not found then return jsonb_build_object('ok', false, 'reason', 'missing'); end if;
  else
    select * into s from public.roadmap_stages where id = nullif(p ->> 'stage_id', '')::uuid for update;
    if not found then return jsonb_build_object('ok', false, 'reason', 'missing'); end if;
    k.id := gen_random_uuid(); k.stage_id := s.id; k.is_custom := true; k.is_done := false; k.is_required := false; k.notes := ''; k.owner_role := 'owner'; k.category := 'product';
    select coalesce(max(order_index), 0) + 1 into k.order_index from public.roadmap_tasks where stage_id = s.id;
  end if;
  if p ? 'title' then k.title := btrim(p ->> 'title'); end if;
  if p ? 'category' then k.category := p ->> 'category'; end if;
  if p ? 'owner_role' then k.owner_role := p ->> 'owner_role'; end if;
  if p ? 'is_required' then k.is_required := (p ->> 'is_required')::boolean; end if;
  if p ? 'due_date' then k.due_date := nullif(p ->> 'due_date', '')::date; end if;
  if p ? 'notes' then k.notes := btrim(coalesce(p ->> 'notes', '')); end if;
  if p ? 'evidence_url' then k.evidence_url := nullif(btrim(p ->> 'evidence_url'), ''); end if;
  if p ? 'is_done' then k.is_done := (p ->> 'is_done')::boolean; end if;
  k.completed_at := case when k.is_done then coalesce(k.completed_at, now()) end;
  if coalesce(k.title, '') = '' then return jsonb_build_object('ok', false, 'reason', 'title'); end if;
  if k.evidence_url is not null and k.evidence_url !~ '^https://[^\s<>"]+$' then return jsonb_build_object('ok', false, 'reason', 'url'); end if;
  if k.is_done and k.category in ('legal', 'tax') and k.notes = '' and k.evidence_url is null then return jsonb_build_object('ok', false, 'reason', 'proof'); end if;
  insert into public.roadmap_tasks select k.* on conflict (id) do update set title = excluded.title, category = excluded.category, owner_role = excluded.owner_role, is_required = excluded.is_required,
    is_done = excluded.is_done, due_date = excluded.due_date, notes = excluded.notes, evidence_url = excluded.evidence_url, completed_at = excluded.completed_at;
  return public.razom_roadmap();
exception when check_violation or not_null_violation or invalid_text_representation or datetime_field_overflow or invalid_datetime_format then
  return jsonb_build_object('ok', false, 'reason', 'input');
end $$;

create or replace function public.razom_roadmap_task_delete(p_id uuid) returns jsonb
  language plpgsql security definer set search_path = public as $$
begin
  if not public.razom_is_admin() then return jsonb_build_object('ok', false, 'reason', 'admin'); end if;
  delete from public.roadmap_tasks where id = p_id and is_custom;
  if not found then return jsonb_build_object('ok', false, 'reason', 'fixed'); end if;
  return public.razom_roadmap();
end $$;

-- ---------- Etappe: complete (alle Pflichtaufgaben erledigt, öffnet die nächste) | unlock (vorzeitig von Hand) | reopen ----------
create or replace function public.razom_roadmap_stage(p_id uuid, p_act text) returns jsonb
  language plpgsql security definer set search_path = public as $$
declare s public.roadmap_stages;
begin
  if not public.razom_is_admin() then return jsonb_build_object('ok', false, 'reason', 'admin'); end if;
  perform 1 from public.roadmap_stages order by order_index for update;
  select * into s from public.roadmap_stages where id = p_id;
  if not found then return jsonb_build_object('ok', false, 'reason', 'missing'); end if;
  if p_act = 'complete' and s.status = 'active' then
    if not exists (select 1 from public.roadmap_tasks where stage_id = s.id) or exists (select 1 from public.roadmap_tasks where stage_id = s.id and is_required and not is_done) then
      return jsonb_build_object('ok', false, 'reason', 'open_tasks'); end if;
    update public.roadmap_stages set status = 'completed', completed_at = now() where id = s.id;
    update public.roadmap_stages set status = 'active', unlocked_at = now() where order_index = s.order_index + 1 and status = 'locked';
  elsif p_act = 'unlock' and s.status = 'locked' then
    update public.roadmap_stages set status = 'active', unlocked_at = now() where id = s.id;
  elsif p_act = 'reopen' and s.status = 'completed' then
    update public.roadmap_stages set status = 'active', completed_at = null where id = s.id;
  else return jsonb_build_object('ok', false, 'reason', 'state'); end if;
  return public.razom_roadmap();
end $$;

-- ---------- Erstes Befüllen, nur solange nichts eingetragen ist: {"stages": [{title, description, metric_label, metric_value, tasks: [{title, category, owner_role, required, done, notes}]}]} ----------
create or replace function public.razom_roadmap_fill(p jsonb) returns jsonb
  language plpgsql security definer set search_path = public as $$
declare s jsonb; k jsonb; sid uuid; i integer := 0; n integer; d boolean;
begin
  if not public.razom_is_admin() then return jsonb_build_object('ok', false, 'reason', 'admin'); end if;
  lock table public.roadmap_stages in share row exclusive mode;
  if exists (select 1 from public.roadmap_stages) then return jsonb_build_object('ok', false, 'reason', 'filled'); end if;
  if jsonb_typeof(p -> 'stages') is distinct from 'array' or jsonb_array_length(p -> 'stages') not between 1 and 5 then return jsonb_build_object('ok', false, 'reason', 'input'); end if;
  for s in select value from jsonb_array_elements(p -> 'stages') with ordinality order by ordinality loop
    i := i + 1; n := 0;
    insert into public.roadmap_stages (order_index, title, description, target_metric_label, target_metric_value, status, unlocked_at)
      values (i, btrim(s ->> 'title'), coalesce(s ->> 'description', ''), coalesce(s ->> 'metric_label', ''), coalesce(s ->> 'metric_value', ''), case when i = 1 then 'active' else 'locked' end, case when i = 1 then now() end)
      returning id into sid;
    for k in select value from jsonb_array_elements(coalesce(s -> 'tasks', '[]'::jsonb)) with ordinality order by ordinality loop
      n := n + 1; d := coalesce((k ->> 'done')::boolean, false); if n > 60 then raise check_violation; end if;
      insert into public.roadmap_tasks (stage_id, order_index, title, category, owner_role, is_required, is_done, notes, completed_at)
        values (sid, n, btrim(k ->> 'title'), k ->> 'category', coalesce(k ->> 'owner_role', 'owner'), coalesce((k ->> 'required')::boolean, true), d, btrim(coalesce(k ->> 'notes', '')), case when d then now() end);
    end loop;
  end loop;
  return public.razom_roadmap();
exception when check_violation or not_null_violation or invalid_text_representation or invalid_parameter_value then
  return jsonb_build_object('ok', false, 'reason', 'input');   -- alles oder nichts
end $$;

do $$ declare f text; begin
  foreach f in array array['razom_roadmap()', 'razom_roadmap_metrics()', 'razom_roadmap_task(jsonb)', 'razom_roadmap_task_delete(uuid)', 'razom_roadmap_stage(uuid, text)', 'razom_roadmap_fill(jsonb)'] loop
    execute format('revoke all on function public.%s from public, anon', f); execute format('grant execute on function public.%s to authenticated', f);
  end loop; end $$;

notify pgrst, 'reload schema';
