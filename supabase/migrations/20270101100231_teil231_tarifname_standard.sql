-- Teil 231: Schreibfehler im Namen des Kundentarifs: „Razom Standart“ → „Razom Standard“.
-- Der Schlüssel „standart“ bleibt, weil Kundenkarten darauf verweisen. Ein vom Admin selbst geänderter Name wird nicht angefasst.
-- Der Trigger client_tariffs_teil66_push würde alle Angaben der verknüpften Kundenkarten neu in die Profile schreiben;
-- hier ändert sich nur der Name, deshalb ist er für diese eine Änderung aus und der Name wird direkt nachgezogen.
alter table public.client_tariffs disable trigger client_tariffs_teil66_push;
update public.client_tariffs set name = 'Razom Standard' where key = 'standart' and name = 'Razom Standart';
alter table public.client_tariffs enable trigger client_tariffs_teil66_push;

do $$
begin
  perform set_config('razom.trusted', '1', true); perform set_config('razom.sync', '1', true);
  update public.profiles set discount_name = 'Razom Standard' where discount_name = 'Razom Standart';
  perform set_config('razom.trusted', '', true); perform set_config('razom.sync', '', true);
end $$;
