begin;

create table public.notebook_editors (
    notebook_id uuid not null references public.notebooks(id) on delete cascade,
    user_id uuid not null references public.rubium_users(id) on delete cascade,
    primary key (notebook_id, user_id)
);

alter table public.notebook_editors enable row level security;
revoke all on public.notebook_editors from public, anon, authenticated;
grant select, insert, delete on public.notebook_editors to service_role;

create function public.set_notebook_editor(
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
        insert into public.notebook_editors values (p_notebook, p_editor) on conflict do nothing;
    else
        delete from public.notebook_editors where notebook_id = p_notebook and user_id = p_editor;
    end if;
    return '{"status":"ok"}';
end;
$$;

create function public.edit_notebook(p_notebook uuid, p_user uuid, p_change jsonb)
returns jsonb
language plpgsql
set search_path = ''
as $$
declare
    notebook public.notebooks%rowtype;
    is_owner boolean;
    document jsonb;
    page_change jsonb;
    page_path text[];
    current_text jsonb;
begin
    -- Access changes and saves lock the same row, including across API instances.
    select * into notebook from public.notebooks where id = p_notebook for update;
    if not found then return '{"status":"not_found"}'; end if;
    is_owner := notebook.user_id is not distinct from p_user;
    if not is_owner and not exists (
        select 1 from public.notebook_editors where notebook_id = p_notebook and user_id = p_user
    ) then return '{"status":"forbidden"}'; end if;

    if p_change is null then
        return jsonb_build_object('status', 'ok', 'can_manage', is_owner, 'title', notebook.title,
                                  'content', notebook.content);
    end if;

    document := coalesce(notebook.content, 'null'::jsonb);
    if p_change ? 'replacement' then
        if not is_owner then return '{"status":"forbidden"}'; end if;
        if document is distinct from (p_change -> 'base') then
            if document = (p_change -> 'replacement') then return '{"status":"ok"}'; end if;
            return '{"status":"conflict"}';
        end if;
        document := p_change -> 'replacement';
    else
        for page_change in select value from jsonb_array_elements(p_change -> 'pages') loop
            begin
                select array['sections', (s.position - 1)::text, 'pages', (p.position - 1)::text, 'content']
                    into strict page_path
                    from jsonb_array_elements(
                        case when jsonb_typeof(document -> 'sections') = 'array' then document -> 'sections' end
                    ) with ordinality as s(value, position)
                    cross join lateral jsonb_array_elements(
                        case when jsonb_typeof(s.value -> 'pages') = 'array' then s.value -> 'pages' end
                    ) with ordinality as p(value, position)
                    where s.value ->> 'id' = page_change ->> 'section_id'
                      and p.value ->> 'id' = page_change ->> 'page_id';
            exception when no_data_found or too_many_rows then
                return '{"status":"conflict"}';
            end;

            current_text := coalesce(document #> page_path, 'null'::jsonb);
            if current_text = (page_change -> 'content') then continue; end if;
            if current_text is distinct from (page_change -> 'base') then
                return '{"status":"conflict"}';
            end if;
            document := jsonb_set(document, page_path, page_change -> 'content');
        end loop;
    end if;

    if document is distinct from coalesce(notebook.content, 'null'::jsonb) then
        update public.notebooks set content = document, updated_at = clock_timestamp() where id = p_notebook;
    end if;
    return '{"status":"ok"}';
end;
$$;

revoke execute on function public.set_notebook_editor(uuid, uuid, uuid, boolean) from public, anon, authenticated;
revoke execute on function public.edit_notebook(uuid, uuid, jsonb) from public, anon, authenticated;
grant execute on function public.set_notebook_editor(uuid, uuid, uuid, boolean) to service_role;
grant execute on function public.edit_notebook(uuid, uuid, jsonb) to service_role;

commit;
