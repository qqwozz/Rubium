-- Run against an isolated database after applying both notebook migrations
-- to the fixture schema in notebook_collaboration_fixture.sql.
begin;

do $$
declare
    owner_id constant uuid := '10000000-0000-0000-0000-000000000001';
    editor_id constant uuid := '10000000-0000-0000-0000-000000000002';
    outsider_id constant uuid := '10000000-0000-0000-0000-000000000003';
    notebook_id constant uuid := '20000000-0000-0000-0000-000000000001';
    original constant jsonb := '{"sections":[{"id":"s","pages":[
        {"id":"p1","title":"One","source_task_id":"task","content":"one"},
        {"id":"p2","title":"Two","content":"two"}
    ]}]}';
    first_edit constant jsonb := '{"pages":[{"section_id":"s","page_id":"p1","base":"one","content":"owner edit"}]}';
    second_edit constant jsonb := '{"pages":[{"section_id":"s","page_id":"p2","base":"two","content":"editor edit"}]}';
    result jsonb;
    saved jsonb;
    deleted_page jsonb;
    timestamp_after_merge timestamptz;
begin
    insert into public.rubium_users(id) values (owner_id), (editor_id), (outsider_id);
    insert into public.notebooks(id, user_id, title, content) values (notebook_id, owner_id, 'Shared', original);

    assert not has_function_privilege('authenticated', 'public.edit_notebook(uuid,uuid,jsonb)', 'execute');
    assert not has_function_privilege('anon', 'public.set_notebook_editor(uuid,uuid,uuid,boolean)', 'execute');
    assert public.edit_notebook(notebook_id, outsider_id, null) ->> 'status' = 'forbidden';
    assert public.set_notebook_editor(notebook_id, outsider_id, editor_id, true) ->> 'status' = 'forbidden';
    assert public.set_notebook_editor(notebook_id, owner_id, editor_id, true) ->> 'status' = 'ok';
    assert public.set_notebook_editor(notebook_id, owner_id, editor_id, true) ->> 'status' = 'ok';
    assert public.set_notebook_editor(notebook_id, owner_id, outsider_id, true) ->> 'status' = 'editor_limit';
    assert public.edit_notebook(notebook_id, outsider_id, null) ->> 'status' = 'forbidden';

    result := public.edit_notebook(notebook_id, editor_id, null);
    assert result ->> 'status' = 'ok' and result -> 'can_manage' = 'false'::jsonb;
    assert result -> 'content' = original;
    result := public.edit_notebook(notebook_id, owner_id, null);
    assert result -> 'content' = original and result -> 'can_manage' = 'true'::jsonb;
    assert public.edit_notebook(notebook_id, editor_id, jsonb_build_object('base', original, 'replacement', original))
        ->> 'status' = 'forbidden';

    -- Both users loaded the original snapshot before either submitted a save.
    set local role service_role;
    assert public.edit_notebook(notebook_id, owner_id, first_edit) ->> 'status' = 'ok';
    assert public.edit_notebook(notebook_id, editor_id, second_edit) ->> 'status' = 'ok';
    reset role;
    select content, updated_at into saved, timestamp_after_merge from public.notebooks where id = notebook_id;
    assert saved #>> '{sections,0,pages,0,content}' = 'owner edit';
    assert saved #>> '{sections,0,pages,0,source_task_id}' = 'task';
    assert saved #>> '{sections,0,pages,1,content}' = 'editor edit';
    assert public.edit_notebook(notebook_id, owner_id, null) -> 'content' = saved;
    assert public.edit_notebook(notebook_id, editor_id, null) -> 'content' = saved;
    assert public.edit_notebook(notebook_id, owner_id, first_edit) ->> 'status' = 'ok';
    assert (select updated_at from public.notebooks where id = notebook_id) = timestamp_after_merge;

    -- A conflict on the second page rejects the whole batch.
    assert public.edit_notebook(notebook_id, editor_id, '{"pages":[
        {"section_id":"s","page_id":"p2","base":"editor edit","content":"should roll back"},
        {"section_id":"s","page_id":"p1","base":"one","content":"stale competing edit"}
    ]}') ->> 'status' = 'conflict';
    assert (select content from public.notebooks where id = notebook_id) = saved;

    assert public.edit_notebook(notebook_id, owner_id, jsonb_build_object('base', original, 'replacement', '{"sections":[]}'::jsonb))
        ->> 'status' = 'conflict';
    deleted_page := saved #- '{sections,0,pages,0}';
    assert public.edit_notebook(notebook_id, owner_id, jsonb_build_object('base', saved, 'replacement', deleted_page))
        ->> 'status' = 'ok';
    assert public.edit_notebook(notebook_id, editor_id, first_edit) ->> 'status' = 'conflict';
    assert (select content from public.notebooks where id = notebook_id) = deleted_page;

    assert public.set_notebook_editor(notebook_id, editor_id, outsider_id, true) ->> 'status' = 'forbidden';
    assert public.set_notebook_editor(notebook_id, owner_id, editor_id, false) ->> 'status' = 'ok';
    assert public.edit_notebook(notebook_id, editor_id, second_edit) ->> 'status' = 'forbidden';
    assert public.edit_notebook(notebook_id, editor_id, null) ->> 'status' = 'forbidden';
    assert public.set_notebook_editor(notebook_id, owner_id, outsider_id, true) ->> 'status' = 'ok';
    assert public.edit_notebook(notebook_id, outsider_id, null) ->> 'status' = 'ok';
end;
$$;

rollback;
