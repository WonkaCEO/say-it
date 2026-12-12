-- Say it: one-time database setup. Paste all of this into Supabase > SQL Editor > New query, then Run.

-- 1. One table holds every synced record (stickers, recordings, logs, settings) as JSON.
create table if not exists public.items (
  user_id    uuid not null default auth.uid() references auth.users on delete cascade,
  store      text not null,
  id         text not null,
  data       jsonb,
  deleted    boolean not null default false,
  updated_at timestamptz not null default now(),
  primary key (user_id, store, id)
);
create index if not exists items_pull on public.items (user_id, updated_at);

-- The server stamps the time on every change, so iPads can ask "what changed since I last looked?"
create or replace function public.items_touch() returns trigger
language plpgsql as $$ begin new.updated_at := clock_timestamp(); return new; end $$;
drop trigger if exists items_touch on public.items;
create trigger items_touch before insert or update on public.items
  for each row execute function public.items_touch();

-- 2. Row-level security: a signed-in account can only see and change its own rows.
alter table public.items enable row level security;
drop policy if exists "own rows" on public.items;
create policy "own rows" on public.items for all to authenticated
  using (user_id = auth.uid()) with check (user_id = auth.uid());

-- 3. Private storage for photos and recordings, one folder per account.
insert into storage.buckets (id, name, public) values ('media', 'media', false)
  on conflict (id) do nothing;
drop policy if exists "media own read" on storage.objects;
drop policy if exists "media own insert" on storage.objects;
drop policy if exists "media own update" on storage.objects;
drop policy if exists "media own delete" on storage.objects;
create policy "media own read" on storage.objects for select to authenticated
  using (bucket_id = 'media' and (storage.foldername(name))[1] = auth.uid()::text);
create policy "media own insert" on storage.objects for insert to authenticated
  with check (bucket_id = 'media' and (storage.foldername(name))[1] = auth.uid()::text);
create policy "media own update" on storage.objects for update to authenticated
  using (bucket_id = 'media' and (storage.foldername(name))[1] = auth.uid()::text);
create policy "media own delete" on storage.objects for delete to authenticated
  using (bucket_id = 'media' and (storage.foldername(name))[1] = auth.uid()::text);
