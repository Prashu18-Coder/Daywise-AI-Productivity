-- Run in Supabase SQL editor (after 001 and 002).
alter table public.tasks
  add column if not exists category text,
  add column if not exists due_time time,
  add column if not exists duration_min int check (duration_min is null or duration_min > 0);
alter table public.study_sessions
  add column if not exists task_id uuid references public.tasks on delete set null;
notify pgrst, 'reload schema';
