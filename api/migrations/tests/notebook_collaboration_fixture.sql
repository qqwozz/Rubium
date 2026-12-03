-- For an empty, disposable database used for the collaboration suite.
create role anon;
create role authenticated;
create role service_role bypassrls;

create table public.rubium_users (id uuid primary key);
create table public.notebooks (
    id uuid primary key,
    user_id uuid not null references public.rubium_users(id),
    title text not null,
    content jsonb,
    updated_at timestamptz
);
grant usage on schema public to service_role;
grant select on public.rubium_users to service_role;
grant select, update on public.notebooks to service_role;
