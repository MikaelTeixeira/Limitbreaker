alter table routines
  add column if not exists weekdays smallint[] not null default '{}';

-- CHECK não aceita subconsulta, então a função imutável valida 1..7 sem repetidos.
create or replace function routine_weekdays_valid(days smallint[])
returns boolean
language sql
immutable
as 'select cardinality(days) <= 7 and days <@ array[1, 2, 3, 4, 5, 6, 7]::smallint[] and cardinality(days) = (select count(distinct d) from unnest(days) as d)';

alter table routines drop constraint if exists routines_weekdays_valid;
alter table routines
  add constraint routines_weekdays_valid check (routine_weekdays_valid(weekdays));
