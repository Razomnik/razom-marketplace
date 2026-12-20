-- RAZOM · Teil 91: „Meine Daten“ – Kunde löscht freiwillige Angaben selbst (Art. 17 DSGVO, Datenminimierung Art. 5 Abs. 1 lit. c)
--
-- Pflicht für Anfragen bleiben nur Vor- und Nachname (lateinisch) und die über Telegram bestätigte Telefonnummer.
-- Freiwillig (jederzeit selbst löschbar): Geburtsdatum (wichtig für Terminbuchungen bei Behörden/Ärzten),
-- Wohnadresse, Rechnungsanschrift (für Rechnungen ab 250 € nötig, § 14 Abs. 4 UStG / § 33 UStDV), E-Mail, Notiz.
-- Geburtsdatum später neu eingetragen → birth_date_set_at = jetzt (Teil 82), Geburtstagsgutschein frühestens nach 30 Tagen.

create or replace function public.my_client_forget(p_field text) returns jsonb
  language plpgsql security definer set search_path = public as $$
declare c public.clients;
begin
  if auth.uid() is null then return jsonb_build_object('ok', false, 'reason', 'auth'); end if;
  if p_field is null or p_field not in ('birth_date', 'address', 'billing', 'email', 'extra_contacts') then
    return jsonb_build_object('ok', false, 'reason', 'field');
  end if;
  select * into c from public.clients where profile_id = auth.uid();
  if not found then return jsonb_build_object('ok', false, 'reason', 'no_card'); end if;
  if p_field = 'birth_date' then
    update public.clients set birth_date = null, birth_date_set_at = null where id = c.id;
    -- Profil direkt mit leeren (Push-Trigger überträgt NULL nicht in jedem Fall)
    perform set_config('razom.trusted', '1', true);
    update public.profiles set birth_date = null where id = auth.uid();
    perform set_config('razom.trusted', '', true);
  elsif p_field = 'address' then
    update public.clients set street = '', house_number = '', postal_code = '', city = '' where id = c.id;
    perform set_config('razom.trusted', '1', true);
    update public.profiles set street = '', house_number = '', postal_code = '', city = '', address = null where id = auth.uid();
    perform set_config('razom.trusted', '', true);
  elsif p_field = 'billing' then
    update public.clients set needs_invoice = false, billing_street = '', billing_house_number = '', billing_zip = '', billing_city = '' where id = c.id;
  elsif p_field = 'email' then
    update public.clients set email = '' where id = c.id;
  else
    update public.clients set extra_contacts = '' where id = c.id;
  end if;
  return jsonb_build_object('ok', true, 'field', p_field);
end $$;
revoke all on function public.my_client_forget(text) from public, anon;
grant execute on function public.my_client_forget(text) to authenticated;
