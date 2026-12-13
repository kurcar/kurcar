-- Kurcar: un mismo coche (matrícula) solo lo puede cazar UN jugador.
-- Se puede ejecutar varias veces sin error. Pegar en Supabase → SQL Editor → Run.
--
-- No se guarda la matrícula: solo una "huella" (hash) que hace el móvil,
-- de la que no se puede sacar la matrícula de vuelta.

create table if not exists public.kurcar_matriculas (
  h        text primary key check (h ~ '^[0-9a-f]{32}$'),
  user_id  uuid not null references auth.users(id) on delete cascade,
  creado   timestamptz not null default now()
);
create index if not exists kurcar_matriculas_user on public.kurcar_matriculas(user_id, creado);

alter table public.kurcar_matriculas enable row level security;
revoke all on public.kurcar_matriculas from anon, authenticated;

-- Reserva la matrícula para el jugador que caza.
-- Devuelve 'tuya' (libre o ya era suya) u 'otro' (la cazó otro jugador).
create or replace function public.kurcar_matricula_reservar(huella text)
returns text
language plpgsql
security definer
set search_path = public
as $$
declare
  yo uuid := auth.uid();
  dueno uuid;
begin
  if yo is null then raise exception 'sin_cuenta'; end if;
  huella := lower(coalesce(huella, ''));
  if huella !~ '^[0-9a-f]{32}$' then raise exception 'huella_mala'; end if;

  select user_id into dueno from kurcar_matriculas where h = huella;
  if dueno is not null then
    return case when dueno = yo then 'tuya' else 'otro' end;
  end if;

  -- freno contra quien quiera "reservar" matrículas a lo loco
  if (select count(*) from kurcar_matriculas
        where user_id = yo and creado > now() - interval '1 day') >= 40 then
    raise exception 'demasiadas';
  end if;

  insert into kurcar_matriculas(h, user_id) values (huella, yo)
    on conflict (h) do nothing;
  select user_id into dueno from kurcar_matriculas where h = huella;
  return case when dueno = yo then 'tuya' else 'otro' end;
end $$;

revoke all on function public.kurcar_matricula_reservar(text) from public, anon;
grant execute on function public.kurcar_matricula_reservar(text) to authenticated;

-- Apuntar los coches que ya estaban cazados (el primero que lo cazó se lo queda).
insert into public.kurcar_matriculas(h, user_id, creado)
select distinct on (c.datos->>'h') c.datos->>'h', c.user_id,
       coalesce(to_timestamp((c.datos->>'t')::double precision / 1000), now())
from public.cartas c
where (c.datos->>'h') ~ '^[0-9a-f]{32}$'
  and coalesce(c.datos->>'t', '') ~ '^[0-9]+$'
order by c.datos->>'h', (c.datos->>'t')::double precision
on conflict (h) do nothing;
