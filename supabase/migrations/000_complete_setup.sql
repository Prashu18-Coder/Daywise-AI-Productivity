-- Daywise: ONE-SHOT, RE-RUNNABLE setup. Paste into Supabase SQL Editor and Run.
-- Safe to run any number of times, on a fresh or a half-set-up project.
-- Fixes: PGRST205 "Could not find the table 'public.reminders' in the schema cache".

create extension if not exists pgcrypto;

-- ---------- core (001) ----------
create table if not exists public.tasks (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null default auth.uid() references auth.users on delete cascade,
  title text not null check (length(trim(title)) > 0),
  notes text,
  priority text not null default 'medium' check (priority in ('low','medium','high','urgent')),
  status text not null default 'not_started' check (status in ('not_started','in_progress','completed','cancelled')),
  due_date date,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create table if not exists public.exams (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null default auth.uid() references auth.users on delete cascade,
  name text not null,
  exam_date date,
  created_at timestamptz not null default now()
);
create table if not exists public.subjects (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null default auth.uid() references auth.users on delete cascade,
  exam_id uuid not null references public.exams on delete cascade,
  name text not null,
  target_hours numeric not null default 0 check (target_hours >= 0),
  created_at timestamptz not null default now()
);
create table if not exists public.topics (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null default auth.uid() references auth.users on delete cascade,
  subject_id uuid not null references public.subjects on delete cascade,
  name text not null,
  completed boolean not null default false,
  needs_revision boolean not null default false,
  created_at timestamptz not null default now()
);
create table if not exists public.study_sessions (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null default auth.uid() references auth.users on delete cascade,
  subject_id uuid references public.subjects on delete set null,
  kind text not null default 'focus' check (kind in ('focus','break')),
  minutes int not null check (minutes > 0),
  started_at timestamptz not null default now()
);

-- ---------- v2 columns (003) ----------
alter table public.tasks
  add column if not exists category text,
  add column if not exists due_time time,
  add column if not exists duration_min int check (duration_min is null or duration_min > 0);
alter table public.study_sessions
  add column if not exists task_id uuid references public.tasks on delete set null;

-- ---------- v4 columns + tables (004) ----------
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
  days int[] not null default '{1,2,3,4,5,6,7}',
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

-- ---------- indexes ----------
create index if not exists tasks_user_status_due on public.tasks (user_id, status, due_date);
create index if not exists subjects_exam on public.subjects (exam_id);
create index if not exists topics_subject on public.topics (subject_id);
create index if not exists sessions_user_started on public.study_sessions (user_id, started_at);
create index if not exists reminders_user_time on public.reminders (user_id, remind_at);
create index if not exists habit_logs_user_day on public.habit_logs (user_id, day);
create index if not exists notes_user on public.notes (user_id, pinned, updated_at);

-- ---------- updated_at triggers ----------
create or replace function public.touch_updated_at() returns trigger language plpgsql as
$$ begin new.updated_at = now(); return new; end $$;
drop trigger if exists tasks_touch on public.tasks;
create trigger tasks_touch before update on public.tasks for each row execute function public.touch_updated_at();
drop trigger if exists notes_touch on public.notes;
create trigger notes_touch before update on public.notes for each row execute function public.touch_updated_at();
drop trigger if exists settings_touch on public.user_settings;
create trigger settings_touch before update on public.user_settings for each row execute function public.touch_updated_at();

-- ---------- row level security ----------
do $$
declare t text;
begin
  foreach t in array array['tasks','exams','subjects','topics','study_sessions','reminders','habits','habit_logs','notes','files','user_settings'] loop
    execute format('alter table public.%I enable row level security', t);
    execute format('drop policy if exists "own rows" on public.%I', t);
    execute format(
      'create policy "own rows" on public.%I for all to authenticated
         using (user_id = auth.uid()) with check (user_id = auth.uid())', t);
  end loop;
end $$;

-- ---------- API grants (002) ----------
grant usage on schema public to authenticated;
grant select, insert, update, delete on
  public.tasks, public.exams, public.subjects, public.topics, public.study_sessions,
  public.reminders, public.habits, public.habit_logs, public.notes, public.files, public.user_settings
  to authenticated;

-- ---------- private storage bucket for the Notes & Files vault ----------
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

-- make PostgREST see the new tables immediately
notify pgrst, 'reload schema';
