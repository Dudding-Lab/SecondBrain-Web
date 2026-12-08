create function second_brain_api.search_knowledge(
  p_topic text,
  p_query text default null,
  p_limit integer default 10
)
returns table (
  id uuid, predicate text, value_json jsonb,
  source_title text, source_url text,
  valid_from timestamptz, valid_until timestamptz, recorded_at timestamptz
)
language sql stable security invoker
set search_path = ''
as $$
  select f.id, f.predicate, f.value_json, s.title, s.source_url,
         f.valid_from, f.valid_until, f.recorded_at
    from second_brain.facts as f
    join second_brain.workspaces as w on w.id = f.workspace_id
    join second_brain.sources as s on s.workspace_id = f.workspace_id and s.id = f.source_id
   where w.owner_user_id = (select auth.uid())
     and coalesce((select auth.jwt()) ->> 'is_anonymous', 'false') = 'false'
     and p_topic ~ '^[a-z][a-z0-9_]{0,39}$'
     and pg_catalog.split_part(f.predicate, '.', 1) = p_topic
     and pg_catalog.strpos(f.predicate, '.') > 0
     and f.statement_kind = 'real_world'
     and f.validation_status = 'verified'
     and f.classification in ('general', 'private')
     and s.access_status = 'permitted' and s.classification in ('general', 'private')
     and (f.valid_from is null or f.valid_from <= pg_catalog.now())
     and (f.valid_until is null or f.valid_until > pg_catalog.now())
     and not exists (
       select 1 from second_brain.facts as replacement
        where replacement.workspace_id = f.workspace_id
          and replacement.supersedes_fact_id = f.id
          and replacement.statement_kind = 'real_world'
          and replacement.validation_status in ('verified', 'superseded')
          and (replacement.valid_from is null or replacement.valid_from <= pg_catalog.now())
     )
     and (nullif(pg_catalog.btrim(p_query), '') is null or (
       pg_catalog.length(p_query) <= 160
       and pg_catalog.to_tsvector('pg_catalog.german'::regconfig,
         f.predicate || ' ' || f.value_json::text)
       @@ pg_catalog.websearch_to_tsquery('pg_catalog.german'::regconfig, p_query)
     ))
   order by coalesce(f.valid_from, f.recorded_at) desc, f.recorded_at desc, f.id
   limit least(greatest(coalesce(p_limit, 10), 1), 20);
$$;

revoke all on function second_brain_api.search_knowledge(text, text, integer)
  from public, anon, authenticated, service_role;
grant execute on function second_brain_api.search_knowledge(text, text, integer) to authenticated;

comment on function second_brain_api.search_knowledge(text, text, integer) is
  'Owner-only scoped search for reviewed, current, sourced knowledge. Does not read documents or import anything.';
