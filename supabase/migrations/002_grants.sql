-- Run this if the app shows "Could not load data" (new Supabase projects do not
-- expose tables created in SQL to the API by default).
grant usage on schema public to authenticated;
grant select, insert, update, delete
  on public.tasks, public.exams, public.subjects, public.topics, public.study_sessions
  to authenticated;
notify pgrst, 'reload schema';
