-- RAZOM · Teil 82: Nachbildung der Supabase-Umgebung für lokale Tests (Rollen anon/authenticated/service_role,
-- auth.uid() aus request.jwt.claim.sub, Storage-Schema) und der Alt-Tabellen, die in Prod ohne Migration entstanden sind.
-- Nur Testdaten, keine echten Personen.
create extension if not exists pgcrypto;
do $$ begin
  create role anon nologin; create role authenticated nologin; create role service_role nologin bypassrls;
  create role authenticator login noinherit;
exception when duplicate_object then null; end $$;
grant anon, authenticated, service_role to authenticator;
grant usage on schema public to anon, authenticated, service_role;
alter default privileges in schema public grant all on tables to anon, authenticated, service_role;
alter default privileges in schema public grant all on sequences to anon, authenticated, service_role;
alter default privileges in schema public grant execute on functions to anon, authenticated, service_role;
create schema if not exists auth;
create table auth.users (last_sign_in_at timestamptz, id uuid primary key default gen_random_uuid(), email text, phone text, raw_user_meta_data jsonb default '{}', banned_until timestamptz, created_at timestamptz default now());
create or replace function auth.uid() returns uuid language sql stable as $$ select nullif(current_setting('request.jwt.claim.sub', true), '')::uuid $$;
create or replace function auth.role() returns text language sql stable as $$ select nullif(current_setting('request.jwt.claim.role', true), '') $$;
create or replace function auth.jwt() returns jsonb language sql stable as $$ select coalesce(nullif(current_setting('request.jwt.claims', true), ''), '{}')::jsonb $$;
grant usage on schema auth to anon, authenticated, service_role;
grant execute on all functions in schema auth to anon, authenticated, service_role;
create schema if not exists storage;
create table storage.buckets (id text primary key, name text, public boolean default false, file_size_limit bigint, allowed_mime_types text[], created_at timestamptz default now());
create table storage.objects (id uuid primary key default gen_random_uuid(), bucket_id text references storage.buckets(id), name text, owner uuid, metadata jsonb, created_at timestamptz default now(), updated_at timestamptz default now(), last_accessed_at timestamptz default now());
alter table storage.objects enable row level security;
create or replace function storage.foldername(name text) returns text[] language sql immutable as $$ select (string_to_array(name, '/'))[1:array_length(string_to_array(name, '/'),1)-1] $$;
grant usage on schema storage to anon, authenticated, service_role;
grant all on all tables in schema storage to anon, authenticated, service_role;
grant execute on all functions in schema storage to anon, authenticated, service_role;

-- Alt-Tabellen (in Prod ohne Migration angelegt)
create table public.profiles (id uuid primary key references auth.users(id) on delete cascade, email text, full_name text, role text default 'client',
  phone text, address text, city text, postal_code text, is_verified boolean default false, created_at timestamptz default now(),
  languages jsonb default '[]', services jsonb, tax_number text, has_tax_number boolean default false, iban text, avatar_base64 text,
  subscription_plan text, hourly_rate numeric, km_rate numeric, page_rate numeric, telegram_id bigint, gdpr_consent boolean default false,
  is_sworn boolean default false, bundesland text, company_name text, phone_verified boolean default false, email_verified boolean default false, updated_at timestamptz default now());
create table public.orders (id text primary key default gen_random_uuid()::text, client_id uuid, translator_id uuid, status text default 'offen',
  created_at timestamptz default now(), date text, time text, address text, city text, price numeric, total numeric, language text, service text,
  notes text, client_name text, client_phone text, client_email text, preferred_translator_id uuid, dispatched_to_ids jsonb, assigned_translators jsonb, updated_at timestamptz default now(), agreed_price numeric, package_minutes_used numeric, package_use text, team_parent_id text, description text, contact_phone text, event_address text, order_date text, event_time text, case_number text, ai_transcript text, translator_data text, translator_info text, translator_name text, b2b_payment_method text, completed_at timestamptz, paid_at timestamptz, accepted_at timestamptz, invoice_number text, completion_code text, service_type text, review_text text, delivery_address text, source_doc_base64 text, source_doc_name text);
create table public.offers (id text primary key default gen_random_uuid()::text, order_id text, translator_id uuid, price numeric, message text, status text default 'pending', created_at timestamptz default now());
create table public.messages (id text primary key default gen_random_uuid()::text, order_id text, sender_id uuid, sender_role text, content text, created_at timestamptz default now());
create table public.hour_packages (id uuid primary key default gen_random_uuid(), owner_id uuid, hours numeric, created_at timestamptz default now());
create table public.translator_glossary (id uuid primary key default gen_random_uuid(), translator_id uuid, term text);
create table public.translator_clients (id uuid primary key default gen_random_uuid(), translator_id uuid, name text);
create table public.audit_logs (id uuid primary key default gen_random_uuid(), actor_id uuid, action text, created_at timestamptz default now());
create table public.telegram_bridge_logs (id uuid primary key default gen_random_uuid(), payload jsonb, created_at timestamptz default now());
create table public.platform_settings (id integer primary key default 1, commission_rate numeric default 15, created_at timestamptz default now());
insert into public.platform_settings (id) values (1);
