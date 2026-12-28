-- Teil 158: Rolle bei der ersten Anmeldung (Kunde / Dolmetscher)
-- Anmeldung mit Telegram aus dem Browser: die gewählte Rolle geht mit, damit die Mini App sie bei einem neuen Konto vorauswählt.
-- Nur client oder translator; auf bestehende Profile hat das Feld keine Wirkung (Rolle schützt profiles_teil48_guard bzw. telegram-auth).
alter table public.tg_web_logins add column if not exists role text not null default 'client';
alter table public.tg_web_logins drop constraint if exists tg_web_logins_role_chk;
alter table public.tg_web_logins add constraint tg_web_logins_role_chk check (role in ('client', 'translator'));
