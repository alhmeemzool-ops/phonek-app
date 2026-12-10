-- PhoneK: make the rejected status available when listings.status is an enum.
--
-- The live schema may model status as text or as a PostgreSQL enum. If it is an
-- enum, ALTER TYPE ... ADD VALUE must commit before the value is used, so this
-- runs as its own migration ahead of the transition/constraint migration.

do $$
declare
  status_type text;
  status_is_enum boolean;
begin
  select t.typtype = 'e', format_type(a.atttypid, a.atttypmod)
  into status_is_enum, status_type
  from pg_attribute a
  join pg_type t on t.oid = a.atttypid
  where a.attrelid = 'public.listings'::regclass
    and a.attname = 'status'
    and not a.attisdropped;

  if coalesce(status_is_enum, false) then
    execute format('alter type %s add value if not exists %L', status_type, 'rejected');
  end if;
end;
$$;
