alter table public.stages
  alter column user_id drop not null;

alter table public.stages
  alter column user_id set default gen_random_uuid();
