-- KURCAR: niveles de jugador, clasificación general/semanal y de amigos.
-- Se puede ejecutar varias veces sin error. ANTES: intercambios.sql (apodos) y enlinea.sql (partidas).

-- ========== RESULTADOS DE PARTIDAS EN LÍNEA ==========
-- Los apunta la propia base de datos al terminar cada partida (nadie los puede escribir desde fuera).
-- Puntos: ganar amistosa 3, a muerte 4, extremo 5; empate 1 cada uno; perder 0.
-- Contra el mismo rival solo cuentan las 3 primeras partidas de cada día (para frenar a quien juegue contra sí mismo).
create table if not exists public.kurcar_resultados (
  partida uuid primary key,
  j1 uuid not null references auth.users(id) on delete cascade,
  j2 uuid not null references auth.users(id) on delete cascade,
  ganador uuid,
  apuesta text not null,
  dia date not null default (now() at time zone 'Europe/Madrid')::date,
  pts1 int not null default 0,
  pts2 int not null default 0,
  creada timestamptz not null default now()
);
create index if not exists kurcar_resultados_j1 on public.kurcar_resultados (j1, dia);
create index if not exists kurcar_resultados_j2 on public.kurcar_resultados (j2, dia);
alter table public.kurcar_resultados enable row level security;
revoke all on public.kurcar_resultados from anon, authenticated;

create or replace function public.kurcar_apuntar_resultado()
returns trigger language plpgsql security definer set search_path = '' as $$
declare hoy date := (now() at time zone 'Europe/Madrid')::date; veces int; gana int; a int := 0; b int := 0;
begin
  -- solo partidas de verdad: con rival y al menos 2 duelos jugados
  if new.j2 is null or jsonb_array_length(coalesce(new.historial, '[]'::jsonb)) < 2 then return new; end if;
  select count(*) into veces from public.kurcar_resultados r
    where r.dia = hoy and ((r.j1 = new.j1 and r.j2 = new.j2) or (r.j1 = new.j2 and r.j2 = new.j1));
  if veces < 3 then
    gana := case new.apuesta when 'extremo' then 5 when 'muerte' then 4 else 3 end;
    if new.ganador is null then a := 1; b := 1;
    elsif new.ganador = new.j1 then a := gana;
    else b := gana; end if;
  end if;
  insert into public.kurcar_resultados (partida, j1, j2, ganador, apuesta, dia, pts1, pts2)
    values (new.id, new.j1, new.j2, new.ganador, new.apuesta, hoy, a, b)
    on conflict (partida) do nothing;
  return new;
end $$;
revoke execute on function public.kurcar_apuntar_resultado() from public, anon, authenticated;

-- Se dispara cuando la partida recibe su final ("fin"): ganador decidido, empate o abandono.
drop trigger if exists kurcar_resultado on public.partidas;
create trigger kurcar_resultado after update of fin on public.partidas
  for each row when (old.fin is null and new.fin is not null)
  execute function public.kurcar_apuntar_resultado();

-- ========== NIVELES (experiencia) ==========
-- La experiencia la va sumando el juego. Para que nadie se ponga un nivel inventado de golpe,
-- aquí solo puede subir, y como mucho 3000 puntos al día.
create table if not exists public.kurcar_niveles (
  user_id uuid primary key references auth.users(id) on delete cascade,
  xp int not null default 0,
  nivel int not null default 1,
  dia date not null default (now() at time zone 'Europe/Madrid')::date,
  xp_hoy int not null default 0,
  actualizado timestamptz not null default now()
);
alter table public.kurcar_niveles enable row level security;
revoke all on public.kurcar_niveles from anon, authenticated;

-- Nivel a partir de la experiencia (la misma cuenta que hace el juego):
-- del nivel n al n+1 hacen falta 100 + 50·(n-1) puntos.
create or replace function public.kurcar_nivel_de(xp int)
returns int language plpgsql immutable set search_path = '' as $$
declare n int := 1; falta int := 100; resto int := greatest(xp, 0);
begin
  while resto >= falta and n < 999 loop resto := resto - falta; n := n + 1; falta := falta + 50; end loop;
  return n;
end $$;

-- El juego manda su experiencia total; devuelve la que queda guardada.
create or replace function public.kurcar_guardar_xp(xp int)
returns int language plpgsql security definer set search_path = '' as $$
declare yo uuid := auth.uid(); hoy date := (now() at time zone 'Europe/Madrid')::date; f public.kurcar_niveles; sube int;
begin
  if yo is null then raise exception 'sin_cuenta'; end if;
  insert into public.kurcar_niveles (user_id) values (yo) on conflict do nothing;
  select * into f from public.kurcar_niveles where user_id = yo for update;
  if f.dia <> hoy then f.xp_hoy := 0; end if;
  sube := least(greatest(coalesce(kurcar_guardar_xp.xp, 0) - f.xp, 0), greatest(3000 - f.xp_hoy, 0));
  update public.kurcar_niveles set xp = f.xp + sube, nivel = public.kurcar_nivel_de(f.xp + sube),
    dia = hoy, xp_hoy = f.xp_hoy + sube, actualizado = now() where user_id = yo;
  return f.xp + sube;
end $$;
revoke execute on function public.kurcar_guardar_xp(int) from public, anon;
grant execute on function public.kurcar_guardar_xp(int) to authenticated;

-- ========== AMIGOS ==========
-- Cada uno apunta a sus amigos por el apodo (no hace falta que el otro acepte; solo sirve para la clasificación).
create table if not exists public.kurcar_amigos (
  user_id uuid not null references auth.users(id) on delete cascade,
  amigo uuid not null references auth.users(id) on delete cascade,
  creado timestamptz not null default now(),
  primary key (user_id, amigo)
);
alter table public.kurcar_amigos enable row level security;
revoke all on public.kurcar_amigos from anon, authenticated;

create or replace function public.kurcar_amigo_anadir(apodo text)
returns text language plpgsql security definer set search_path = '' as $$
declare yo uuid := auth.uid(); otro uuid; nombre text;
begin
  if yo is null then raise exception 'sin_cuenta'; end if;
  select p.user_id, p.apodo into otro, nombre from public.perfiles p where lower(p.apodo) = lower(trim(kurcar_amigo_anadir.apodo));
  if otro is null then raise exception 'no_existe'; end if;
  if otro = yo then raise exception 'eres_tu'; end if;
  if (select count(*) from public.kurcar_amigos where user_id = yo) >= 100 then raise exception 'muchos_amigos'; end if;
  insert into public.kurcar_amigos (user_id, amigo) values (yo, otro) on conflict do nothing;
  return nombre;
end $$;
revoke execute on function public.kurcar_amigo_anadir(text) from public, anon;
grant execute on function public.kurcar_amigo_anadir(text) to authenticated;

create or replace function public.kurcar_amigo_quitar(apodo text)
returns void language plpgsql security definer set search_path = '' as $$
declare yo uuid := auth.uid();
begin
  if yo is null then raise exception 'sin_cuenta'; end if;
  delete from public.kurcar_amigos a using public.perfiles p
    where a.user_id = yo and a.amigo = p.user_id and lower(p.apodo) = lower(trim(kurcar_amigo_quitar.apodo));
end $$;
revoke execute on function public.kurcar_amigo_quitar(text) from public, anon;
grant execute on function public.kurcar_amigo_quitar(text) to authenticated;

-- ========== CLASIFICACIÓN ==========
-- vista: 'general' (desde siempre), 'semana' (desde el lunes) o 'amigos' (tú y tus amigos, desde siempre).
-- Devuelve los 50 primeros y, si no estás entre ellos, también tu puesto. Solo salen jugadores con apodo.
create or replace function public.kurcar_clasificacion(vista text default 'general')
returns table (puesto bigint, apodo text, nivel int, puntos bigint, ganadas bigint, jugadas bigint, soy_yo boolean, amigo boolean)
language plpgsql security definer set search_path = '' as $$
declare yo uuid := auth.uid(); desde date := '2000-01-01';
begin
  if yo is null then raise exception 'sin_cuenta'; end if;
  if vista = 'semana' then desde := date_trunc('week', (now() at time zone 'Europe/Madrid'))::date; end if;
  return query
  with filas as (
    select r.j1 as u, r.pts1 as pts, (r.ganador = r.j1) as gano from public.kurcar_resultados r where r.dia >= desde
    union all
    select r.j2, r.pts2, (r.ganador = r.j2) from public.kurcar_resultados r where r.dia >= desde
  ), suma as (
    select f.u, sum(f.pts)::bigint as pts, count(*) filter (where f.gano)::bigint as gan, count(*)::bigint as jug from filas f group by f.u
  ), gente as (
    select p.user_id, p.apodo, coalesce(n.nivel, 1) as niv, coalesce(n.xp, 0) as xp,
      coalesce(s.pts, 0) as pts, coalesce(s.gan, 0) as gan, coalesce(s.jug, 0) as jug,
      exists (select 1 from public.kurcar_amigos a where a.user_id = yo and a.amigo = p.user_id) as es_amigo
    from public.perfiles p
    left join public.kurcar_niveles n on n.user_id = p.user_id
    left join suma s on s.u = p.user_id
    where vista <> 'amigos' or p.user_id = yo
      or exists (select 1 from public.kurcar_amigos a where a.user_id = yo and a.amigo = p.user_id)
  ), orden as (
    select row_number() over (order by g.pts desc, g.niv desc, g.xp desc, g.gan desc, g.apodo) as pos, g.* from gente g
  )
  select o.pos, o.apodo, o.niv, o.pts, o.gan, o.jug, o.user_id = yo, o.es_amigo
    from orden o where o.pos <= 50 or o.user_id = yo order by o.pos;
end $$;
revoke execute on function public.kurcar_clasificacion(text) from public, anon;
grant execute on function public.kurcar_clasificacion(text) to authenticated;
