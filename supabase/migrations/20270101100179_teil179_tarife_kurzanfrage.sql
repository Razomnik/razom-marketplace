-- Teil 179: vollständige Preisliste im Katalog, Anhang zur Anfrage auch als PDF
--   1. razom_client_prices(p_id): Preise einer Person im Katalog (Teil 164: razom_page_prices), nur für Angemeldete.
--      Wer die Preise auf seiner Seite ausblendet, zeigt sie auch hier nicht.
--   2. Speicher „order-files“: PDF erlaubt. Lesen dürfen weiter nur Kunde, Admin und der zugewiesene Dolmetscher (Teil 80).
-- Es werden keine Daten gelöscht. Mehrfach ausführbar.
create or replace function public.razom_client_prices(p_id uuid) returns jsonb
  language sql stable security definer set search_path = public as $$
  select case when g.published and not 'services_and_prices' = any (g.blocks) then '[]'::jsonb else public.razom_page_prices(p.id) end
    from public.profiles p left join public.translator_pages g on g.owner_id = p.id
   where p.id = p_id and auth.uid() is not null and public.razom_tr_public(p.id) and (p.is_visible_in_catalog or public.razom_is_admin())
$$;
revoke all on function public.razom_client_prices(uuid) from public, anon;
grant execute on function public.razom_client_prices(uuid) to authenticated;

do $$ begin
  if to_regclass('storage.buckets') is not null then
    update storage.buckets set allowed_mime_types = array['image/jpeg', 'image/png', 'image/webp', 'application/pdf'] where id = 'order-files';
  end if;
end $$;

notify pgrst, 'reload schema';
