-- Daywise (lite) schema. Run in Supabase SQL editor.
create table public.tasks (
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
create table public.exams (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null default auth.uid() references auth.users on delete cascade,
  name text not null,
  exam_date date,
  created_at timestamptz not null default now()
);
create table public.subjects (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null default auth.uid() references auth.users on delete cascade,
  exam_id uuid not null references public.exams on delete cascade,
  name text not null,
  target_hours numeric not null default 0 check (target_hours >= 0),
  created_at timestamptz not null default now()
);
create table public.topics (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null default auth.uid() references auth.users on delete cascade,
  subject_id uuid not null references public.subjects on delete cascade,
  name text not null,
  completed boolean not null default false,
  needs_revision boolean not null default false,
  created_at timestamptz not null default now()
);
create table public.study_sessions (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null default auth.uid() references auth.users on delete cascade,
  subject_id uuid references public.subjects on delete set null,
  kind text not null default 'focus' check (kind in ('focus','break')),
  minutes int not null check (minutes > 0),
  started_at timestamptz not null default now()
);
create index on public.tasks (user_id, status, due_date);
create index on public.subjects (exam_id);
create index on public.topics (subject_id);
create index on public.study_sessions (user_id, started_at);

create function public.touch_updated_at() returns trigger language plpgsql as
$$ begin new.updated_at = now(); return new; end $$;
create trigger tasks_touch before update on public.tasks
  for each row execute function public.touch_updated_at();

do $$
declare t text;
begin
  foreach t in array array['tasks','exams','subjects','topics','study_sessions'] loop
    execute format('alter table public.%I enable row level security', t);
    execute format(
      'create policy "own rows" on public.%I for all to authenticated
         using (user_id = auth.uid()) with check (user_id = auth.uid())', t);
  end loop;
end $$;
