begin;

-- A notebook already has an owner, so its editor table has one slot.
alter table public.notebook_editors
    add constraint notebook_editors_one_per_notebook unique (notebook_id);

create or replace function public.set_notebook_editor(
    p_notebook uuid, p_user uuid, p_editor uuid, p_enabled boolean
) returns jsonb
language plpgsql
set search_path = ''
as $$
declare
    owner_id uuid;
begin
    select user_id into owner_id from public.notebooks where id = p_notebook for update;
    if not found then return '{"status":"not_found"}'; end if;
    if owner_id is distinct from p_user then return '{"status":"forbidden"}'; end if;

    if p_enabled then
        if p_editor = owner_id or not exists (select 1 from public.rubium_users where id = p_editor) then
            return '{"status":"invalid_editor"}';
        end if;
        insert into public.notebook_editors values (p_notebook, p_editor)
            on conflict (notebook_id) do nothing;
        if not found and not exists (
            select 1 from public.notebook_editors where notebook_id = p_notebook and user_id = p_editor
        ) then
            return '{"status":"editor_limit"}';
        end if;
    else
        delete from public.notebook_editors where notebook_id = p_notebook and user_id = p_editor;
    end if;
    return '{"status":"ok"}';
end;
$$;

commit;
