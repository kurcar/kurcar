-- KURCAR: ver el garaje de otro jugador (desde la clasificación) y premio por invitar amigos. 20-12-2026.
-- Se puede ejecutar varias veces sin error. Va después de clasificacion.sql y matriculas.sql.
-- Pegar en Supabase → SQL Editor → New query → Run.

-- ===================== 1) GARAJE DE OTRO JUGADOR =====================
-- Solo para jugadores con cuenta. Devuelve un resumen: nivel, racha, cuántos cazados y cromos,
-- cuántos pegados en el álbum y la lista de coches distintos (con datos oficiales o limpios).
-- NUNCA devuelve fotos de la calle, el lugar de la caza ni el email.
create or replace function public.kurcar_garaje(apodo text)
returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare
  yo uuid := auth.uid(); otro uuid; nombre text; prog jsonb; dias text[]; d date; n int := 0;
  res jsonb;
begin
  if yo is null then raise exception 'sin_cuenta'; end if;
  select p.user_id, p.apodo into otro, nombre from public.perfiles p where lower(p.apodo) = lower(trim(kurcar_garaje.apodo));
  if otro is null then raise exception 'no_existe'; end if;

  select g.datos into prog from public.progreso g where g.user_id = otro;
  prog := coalesce(prog, '{}'::jsonb);

  -- racha de días jugando (días jugados + días salvados con comodín), contada en hora de Madrid
  select array_agg(x) into dias from (
    select jsonb_array_elements_text(case when jsonb_typeof(prog->'dias') = 'array' then prog->'dias' else '[]'::jsonb end) x
    union
    select jsonb_array_elements_text(case when jsonb_typeof(prog#>'{comodin,dias}') = 'array' then prog#>'{comodin,dias}' else '[]'::jsonb end)
  ) s;
  dias := coalesce(dias, '{}');
  d := (now() at time zone 'Europe/Madrid')::date;
  if not (to_char(d, 'YYYY-MM-DD') = any(dias)) then d := d - 1; end if;
  while to_char(d, 'YYYY-MM-DD') = any(dias) and n < 3650 loop n := n + 1; d := d - 1; end loop;

  with mis as (
    select c.datos, (c.datos ? 't' and coalesce(c.datos->>'premio', '') not in ('true', '1')) as cazada
    from public.cartas c where c.user_id = otro
  ), coches as (
    select m.cazada,
      coalesce(case when not m.cazada then public.kurcar_oficial(m.datos) end, public.kurcar_limpia(m.datos)) as datos
    from mis m
  ), distintos as (
    select c.cazada, c.datos, count(*) as n
    from coches c where coalesce(c.datos->>'marca', '') <> ''
    group by c.cazada, c.datos
  )
  select jsonb_build_object(
    'apodo', nombre,
    'soy_yo', otro = yo,
    'nivel', coalesce((select l.nivel from public.kurcar_niveles l where l.user_id = otro), 1),
    'racha', n,
    'pegados', case when jsonb_typeof(prog->'album') = 'object' then (select count(*) from jsonb_object_keys(prog->'album')) else 0 end,
    'cromos', (select count(*) from mis where not mis.cazada),
    'cazados', (select count(*) from mis where mis.cazada),
    'coches', coalesce((select jsonb_agg(jsonb_build_object('c', di.cazada, 'n', di.n, 'd', di.datos)) from (select * from distintos limit 600) di), '[]'::jsonb)
  ) into res;
  return res;
end $$;
revoke execute on function public.kurcar_garaje(text) from public, anon;
grant execute on function public.kurcar_garaje(text) to authenticated;

-- ===================== 2) INVITAR AMIGOS =====================
-- Cada jugador comparte un enlace con su apodo (…/kurcar/?inv=APODO).
-- El nuevo, al crear su cuenta (máx. 2 días de antigüedad), queda apuntado como invitado: recibe 1 sobre en el móvil.
-- Quien invitó cobra 1 sobre de bronce cuando el invitado ha cazado 3 coches (3 matrículas reservadas
-- y 3 cartas cazadas). Como mucho 5 cobros al mes por jugador, para que no compense hacerse cuentas falsas.
create table if not exists public.kurcar_invitaciones (
  invitado   uuid primary key references auth.users(id) on delete cascade,
  invitador  uuid not null references auth.users(id) on delete cascade,
  creada     timestamptz not null default now(),
  cobrada    timestamptz
);
create index if not exists kurcar_invitaciones_de on public.kurcar_invitaciones(invitador, cobrada);
alter table public.kurcar_invitaciones enable row level security;
revoke all on public.kurcar_invitaciones from anon, authenticated;

-- El nuevo se apunta como invitado de "apodo". Devuelve 'ok', 'ya' (ya estaba apuntado) o 'vieja' (la cuenta no es nueva).
create or replace function public.kurcar_invitado_por(apodo text)
returns text language plpgsql security definer set search_path = '' as $$
declare yo uuid := auth.uid(); otro uuid; alta timestamptz;
begin
  if yo is null then raise exception 'sin_cuenta'; end if;
  select p.user_id into otro from public.perfiles p where lower(p.apodo) = lower(trim(kurcar_invitado_por.apodo));
  if otro is null then raise exception 'no_existe'; end if;
  if otro = yo then raise exception 'eres_tu'; end if;
  if exists (select 1 from public.kurcar_invitaciones i where i.invitado = yo) then return 'ya'; end if;
  select u.created_at into alta from auth.users u where u.id = yo;
  if alta is null or alta < now() - interval '2 days' then return 'vieja'; end if;
  -- quien te invita no puede ser alguien a quien invitaste tú
  if exists (select 1 from public.kurcar_invitaciones i where i.invitado = otro and i.invitador = yo) then return 'vieja'; end if;
  insert into public.kurcar_invitaciones(invitado, invitador) values (yo, otro) on conflict do nothing;
  return 'ok';
end $$;
revoke execute on function public.kurcar_invitado_por(text) from public, anon;
grant execute on function public.kurcar_invitado_por(text) to authenticated;

-- Para quien invita: sus invitados (apodo o "sin apodo aún", coches cazados hasta 3) y cuántos cobros le quedan este mes.
create or replace function public.kurcar_invitaciones_ver()
returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare yo uuid := auth.uid(); mes date := date_trunc('month', now() at time zone 'Europe/Madrid')::date;
begin
  if yo is null then raise exception 'sin_cuenta'; end if;
  return jsonb_build_object(
    'quedan', greatest(0, 5 - (select count(*) from public.kurcar_invitaciones i
                               where i.invitador = yo and i.cobrada is not null
                                 and (i.cobrada at time zone 'Europe/Madrid')::date >= mes)),
    'lista', coalesce((select jsonb_agg(jsonb_build_object(
        'apodo', p.apodo,
        'cazas', least(3, (select count(*) from public.kurcar_matriculas m where m.user_id = i.invitado)),
        'cobrada', i.cobrada is not null) order by i.creada desc)
      from public.kurcar_invitaciones i left join public.perfiles p on p.user_id = i.invitado
      where i.invitador = yo), '[]'::jsonb));
end $$;
revoke execute on function public.kurcar_invitaciones_ver() from public, anon;
grant execute on function public.kurcar_invitaciones_ver() to authenticated;

-- Cobra los premios listos (invitado con 3 cazas). Devuelve los ids de cobro (uno por sobre) para que el móvil
-- no dé dos veces el mismo. Respeta el máximo de 5 al mes.
create or replace function public.kurcar_invitaciones_cobrar()
returns text[] language plpgsql security definer set search_path = '' as $$
declare yo uuid := auth.uid(); mes date := date_trunc('month', now() at time zone 'Europe/Madrid')::date;
  quedan int; r record; ids text[] := '{}';
begin
  if yo is null then raise exception 'sin_cuenta'; end if;
  -- uno detrás de otro para el mismo jugador (dos móviles a la vez no cobran doble)
  perform pg_advisory_xact_lock(hashtext('kurcar_inv_' || yo::text));
  select 5 - count(*) into quedan from public.kurcar_invitaciones i
    where i.invitador = yo and i.cobrada is not null and (i.cobrada at time zone 'Europe/Madrid')::date >= mes;
  for r in
    select i.invitado from public.kurcar_invitaciones i
    where i.invitador = yo and i.cobrada is null
      and (select count(*) from public.kurcar_matriculas m where m.user_id = i.invitado) >= 3
      and (select count(*) from public.cartas c where c.user_id = i.invitado
             and c.datos ? 't' and coalesce(c.datos->>'premio', '') not in ('true', '1')) >= 3
    order by i.creada
  loop
    exit when quedan <= 0;
    update public.kurcar_invitaciones set cobrada = now() where invitado = r.invitado;
    ids := ids || md5('kurcar-inv-' || r.invitado::text);
    quedan := quedan - 1;
  end loop;
  return ids;
end $$;
revoke execute on function public.kurcar_invitaciones_cobrar() from public, anon;
grant execute on function public.kurcar_invitaciones_cobrar() to authenticated;
