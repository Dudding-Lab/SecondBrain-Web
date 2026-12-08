-- Runs on the Supabase database as its migration owner. All fixture writes roll back.
do $test$
declare
  owner_a constant uuid := gen_random_uuid();
  owner_b constant uuid := gen_random_uuid();
  room_a constant uuid := gen_random_uuid();
  room_b constant uuid := gen_random_uuid();
  source_a constant uuid := gen_random_uuid();
  source_b constant uuid := gen_random_uuid();
  denied_source constant uuid := gen_random_uuid();
  old_id constant uuid := gen_random_uuid();
  got text[];
  claims jsonb;
begin
  begin
    insert into auth.users(id, email)
      values (owner_a, owner_a || '@example.invalid'), (owner_b, owner_b || '@example.invalid');
    insert into second_brain.workspaces(id, name, owner_user_id)
      values (room_a,'Synthetic A',owner_a),(room_b,'Synthetic B',owner_b);
    insert into second_brain.sources(id, workspace_id, provider, external_id, title, access_status, classification)
      values (source_a,room_a,'manual','synthetic-a','Synthetic A','permitted','private'),
             (source_b,room_b,'manual','synthetic-b','Synthetic B','permitted','private'),
             (denied_source,room_a,'manual','synthetic-denied','Synthetic denied','revoked','private');
    insert into second_brain.facts(id, workspace_id, predicate, value_json, source_id, statement_kind, validation_status, classification)
      values (old_id,room_a,'pilot.smoke_old','"Alt"'::jsonb,source_a,'real_world','verified','private');
    insert into second_brain.facts(workspace_id,predicate,value_json,source_id,statement_kind,validation_status,classification,valid_from,valid_until,supersedes_fact_id)
      values
        (room_a,'pilot.smoke_current','"Eindeutiger Lesetest"',source_a,'real_world','verified','private',now()-interval '1 day',null,old_id),
        (room_b,'pilot.smoke_other','"Lesetest"',source_b,'real_world','verified','private',null,null,null),
        (room_a,'pilot.smoke_expired','"Lesetest"',source_a,'real_world','verified','private',null,now()-interval '1 day',null),
        (room_a,'pilot.smoke_future','"Lesetest"',source_a,'real_world','verified','private',now()+interval '1 day',null,null),
        (room_a,'pilot.smoke_fiction','"Lesetest"',source_a,'fiction','verified','private',null,null,null),
        (room_a,'pilot.smoke_proposal','"Lesetest"',source_a,'real_world','proposed','private',null,null,null),
        (room_a,'pilot.smoke_confidential','"Lesetest"',source_a,'real_world','verified','confidential',null,null,null),
        (room_a,'pilot.smoke_revoked','"Lesetest"',denied_source,'real_world','verified','private',null,null,null),
        (room_a,'other.smoke_other_topic','"Lesetest"',source_a,'real_world','verified','private',null,null,null);
    if has_function_privilege('anon','second_brain_api.search_knowledge(text,text,integer)','EXECUTE') or
       has_function_privilege('service_role','second_brain_api.search_knowledge(text,text,integer)','EXECUTE') or
       has_table_privilege('authenticated','second_brain.facts','INSERT, UPDATE, DELETE, TRUNCATE')
    then raise exception 'Unexpected effective privileges'; end if;

    perform set_config('role','authenticated',true);
    claims := jsonb_build_object('sub',owner_a,'role','authenticated','is_anonymous',false);
    perform set_config('request.jwt.claim.sub',owner_a::text,true);
    perform set_config('request.jwt.claims',claims::text,true);
    select array_agg(k.predicate) into got from second_brain_api.search_knowledge('pilot') as k;
    if got is distinct from array['pilot.smoke_current'] then raise exception 'Wrong owner results: %',got; end if;
    if (select count(*) from second_brain_api.search_knowledge('pilot','Lesetest')) <> 1
       or exists (select from second_brain_api.search_knowledge('pilot','xyzzyquux'))
       or exists (select from second_brain_api.search_knowledge('pilot',repeat('x',161)))
       or exists (select from second_brain_api.search_knowledge('')) then raise exception 'Unexpected scoped search results'; end if;

    perform set_config('request.jwt.claims',(claims || '{"is_anonymous":true}'::jsonb)::text,true);
    if exists (select from second_brain_api.search_knowledge('pilot')) then raise exception 'Anonymous sign-in can read'; end if;
    perform set_config('request.jwt.claim.sub',owner_b::text,true);
    perform set_config('request.jwt.claims',(claims || jsonb_build_object('sub',owner_b))::text,true);
    select array_agg(k.predicate) into got from second_brain_api.search_knowledge('pilot') as k;
    if got is distinct from array['pilot.smoke_other'] then raise exception 'Cross-owner access or owner denied: %',got; end if;

    perform set_config('role','anon',true);
    begin
      perform * from second_brain_api.search_knowledge('pilot');
      raise exception 'Unauthenticated call unexpectedly succeeded';
    exception when insufficient_privilege then null;
    end;
    raise sqlstate 'SB001' using message = 'Rollback successful synthetic test fixtures';
  exception when sqlstate 'SB001' then
    null; -- Rolls back all fixture writes and temporary role/claim changes above.
  end;
  if exists (select from auth.users where id in (owner_a,owner_b)) then
    raise exception 'Synthetic users were not rolled back';
  end if;
end
$test$;
select true as synthetic_access_matrix_passed;
