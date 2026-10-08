alter table workout_exercises
  add column if not exists position integer;

update workout_exercises e
set position = r.rn
from (
  select id, row_number() over (partition by workout_session_id order by id) as rn
  from workout_exercises
) r
where e.id = r.id and e.position is null;

alter table workout_exercises
  alter column position set not null;

alter table workout_exercises
  drop constraint if exists workout_exercises_position_check;
alter table workout_exercises
  add constraint workout_exercises_position_check check (position >= 1);

create unique index if not exists workout_exercises_session_position_uidx
  on workout_exercises (workout_session_id, position);
