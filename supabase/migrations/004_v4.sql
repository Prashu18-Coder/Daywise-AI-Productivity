-- Daywise v4. Run in the Supabase SQL editor after 001-003.
-- Adds: recurring tasks, task reminders, reminders, habits, notes, files (storage), settings.

alter table public.tasks
  add column if not exists recurrence text not null default 'none'
    check (recurrence in ('none','daily','weekdays','weekly','monthly')),
  add column if not exists remind_before_min int
    check (remind_before_min is null or remind_before_min >= 0);

create table if not exists public.reminders (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null default auth.uid() references auth.users on delete cascade,
  title text not null check (length(trim(title)) > 0),
  note text,
  remind_at timestamptz not null,
  recurrence text not null default 'none' check (recurrence in ('none','daily','weekdays','weekly','monthly')),
  done boolean not null default false,
  created_at timestamptz not null default now()
);

create table if not exists public.habits (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null default auth.uid() references auth.users on delete cascade,
  name text not null check (length(trim(name)) > 0),
  days int[] not null default '{1,2,3,4,5,6,7}',   -- ISO weekdays, 1 = Monday
  archived boolean not null default false,
  created_at timestamptz not null default now()
);

create table if not exists public.habit_logs (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null default auth.uid() references auth.users on delete cascade,
  habit_id uuid not null references public.habits on delete cascade,
  day date not null,
  unique (habit_id, day)
);

create table if not exists public.notes (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null default auth.uid() references auth.users on delete cascade,
  title text not null default '',
  body text not null default '',
  pinned boolean not null default false,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table if not exists public.files (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null default auth.uid() references auth.users on delete cascade,
  name text not null,
  path text not null,
  mime text,
  size_bytes bigint,
  note text,
  created_at timestamptz not null default now()
);

create table if not exists public.user_settings (
  user_id uuid primary key default auth.uid() references auth.users on delete cascade,
  display_name text,
  daily_focus_goal int not null default 60 check (daily_focus_goal between 5 and 1440),
  daily_task_goal int not null default 3 check (daily_task_goal between 1 and 100),
  default_focus_min int not null default 25 check (default_focus_min between 1 and 240),
  reminder_alerts boolean not null default true,
  updated_at timestamptz not null default now()
);

create index if not exists reminders_user_time on public.reminders (user_id, remind_at);
create index if not exists habit_logs_user_day on public.habit_logs (user_id, day);
create index if not exists notes_user on public.notes (user_id, pinned, updated_at);

create trigger notes_touch before update on public.notes
  for each row execute function public.touch_updated_at();
create trigger settings_touch before update on public.user_settings
  for each row execute function public.touch_updated_at();

do $$
declare t text;
begin
  foreach t in array array['reminders','habits','habit_logs','notes','files','user_settings'] loop
    execute format('alter table public.%I enable row level security', t);
    execute format('drop policy if exists "own rows" on public.%I', t);
    execute format(
      'create policy "own rows" on public.%I for all to authenticated
         using (user_id = auth.uid()) with check (user_id = auth.uid())', t);
  end loop;
end $$;

grant select, insert, update, delete
  on public.reminders, public.habits, public.habit_logs, public.notes, public.files, public.user_settings
  to authenticated;

-- Private storage bucket for uploads (20 MB per file). Files live under <user id>/...
insert into storage.buckets (id, name, public, file_size_limit)
values ('vault', 'vault', false, 20971520)
on conflict (id) do nothing;

drop policy if exists "vault read own" on storage.objects;
drop policy if exists "vault insert own" on storage.objects;
drop policy if exists "vault delete own" on storage.objects;
create policy "vault read own" on storage.objects for select to authenticated
  using (bucket_id = 'vault' and (storage.foldername(name))[1] = auth.uid()::text);
create policy "vault insert own" on storage.objects for insert to authenticated
  with check (bucket_id = 'vault' and (storage.foldername(name))[1] = auth.uid()::text);
create policy "vault delete own" on storage.objects for delete to authenticated
  using (bucket_id = 'vault' and (storage.foldername(name))[1] = auth.uid()::text);

notify pgrst, 'reload schema';
