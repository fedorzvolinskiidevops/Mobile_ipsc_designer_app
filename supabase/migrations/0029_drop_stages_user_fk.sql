alter table public.stages
  drop constraint if exists stages_user_id_fkey;

alter table public.stages
  alter column user_id drop default;
