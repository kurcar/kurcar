-- KURCAR: fase 3 "que enganche" (14-12-2026): actividad de amigos, regalos entre amigos y liga semanal.
-- Se puede ejecutar varias veces sin error. ANTES: intercambios.sql (apodos y cartas), enlinea.sql y clasificacion.sql (amigos y niveles).
--
-- AMIGOS DE VERDAD: los dos se han añadido (kurcar_amigos va en un solo sentido). Solo entre amigos de verdad
-- se ve la actividad y se pueden hacer regalos. Así nadie ve lo que haces solo por haberte añadido.

create or replace function public.kurcar_son_amigos(a uuid, b uuid)
returns boolean language sql stable security definer set search_path = '' as $$
  select exists (select 1 from public.kurcar_amigos x where x.user_id = a and x.amigo = b)
     and exists (select 1 from public.kurcar_amigos x where x.user_id = b and x.amigo = a)
$$;
revoke execute on function public.kurcar_son_amigos(uuid, uuid) from public, anon, authenticated;

-- Tus amigos: los que has añadido (y si te han añadido ellos) y los que te han añadido a ti sin que tú los tengas.
create or replace function public.kurcar_amigos_lista()
returns table (apodo text, mio boolean, suyo boolean)
language plpgsql security definer set search_path = '' as $$
declare yo uuid := auth.uid();
begin
  if yo is null then raise exception 'sin_cuenta'; end if;
  return query
  select p.apodo,
    exists (select 1 from public.kurcar_amigos a where a.user_id = yo and a.amigo = p.user_id),
    exists (select 1 from public.kurcar_amigos a where a.user_id = p.user_id and a.amigo = yo)
  from public.perfiles p
  where p.user_id <> yo and p.user_id in (
    select a.amigo from public.kurcar_amigos a where a.user_id = yo
    union select a.user_id from public.kurcar_amigos a where a.amigo = yo)
  order by 2 desc, lower(p.apodo);
end $$;
revoke execute on function public.kurcar_amigos_lista() from public, anon;
grant execute on function public.kurcar_amigos_lista() to authenticated;

-- ========== ACTIVIDAD DE AMIGOS ==========
-- Lo que pasa en el juego de cada uno: cazas, cartas buenas de sobre, páginas del álbum, niveles, rachas,
-- victorias en línea y ascensos de liga. NUNCA el lugar de la caza ni nada personal: solo marca, modelo y rareza.
create table if not exists public.kurcar_actividad (
  id bigint generated always as identity primary key,
  user_id uuid not null references auth.users(id) on delete cascade,
  tipo text not null,
  dato jsonb not null default '{}'::jsonb,
  creado timestamptz not null default now()
);
create index if not exists kurcar_actividad_user on public.kurcar_actividad (user_id, creado desc);
alter table public.kurcar_actividad enable row level security;
revoke all on public.kurcar_actividad from anon, authenticated;

-- El juego apunta lo que haces. Solo tipos conocidos, datos limpios y como mucho 40 al día.
create or replace function public.kurcar_actividad_apuntar(tipo text, dato jsonb default '{}'::jsonb)
returns void language plpgsql security definer set search_path = '' as $$
declare yo uuid := auth.uid(); d jsonb := '{}'::jsonb; t text := kurcar_actividad_apuntar.tipo; x jsonb := coalesce(kurcar_actividad_apuntar.dato, '{}'::jsonb);
begin
  if yo is null then raise exception 'sin_cuenta'; end if;
  if t not in ('caza', 'sobre', 'album', 'nivel', 'racha') then raise exception 'tipo'; end if;
  if (select count(*) from public.kurcar_actividad a where a.user_id = yo and a.creado > now() - interval '1 day') >= 40 then return; end if;
  if t in ('caza', 'sobre') then
    d := public.kurcar_limpia(x);
    d := jsonb_strip_nulls(jsonb_build_object('marca', d->'marca', 'modelo', d->'modelo', 'rareza', d->'rareza'));
    if not (d->>'rareza' in ('comun', 'rara', 'epica', 'legendaria')) then d := d - 'rareza'; end if;
  elsif t = 'album' then
    d := jsonb_build_object('pagina', left(regexp_replace(coalesce(x->>'pagina', ''), '[<>"`]', '', 'g'), 40));
  elsif jsonb_typeof(x->'n') = 'number' then
    d := jsonb_build_object('n', least(greatest((x->>'n')::numeric::int, 0), 100000));
  end if;
  insert into public.kurcar_actividad (user_id, tipo, dato) values (yo, t, d);
  delete from public.kurcar_actividad where creado < now() - interval '15 days';
end $$;
revoke execute on function public.kurcar_actividad_apuntar(text, jsonb) from public, anon;
grant execute on function public.kurcar_actividad_apuntar(text, jsonb) to authenticated;

-- Lo último de tus amigos de verdad (y tuyo), de los últimos 7 días.
create or replace function public.kurcar_actividad_amigos()
returns table (apodo text, tipo text, dato jsonb, creado timestamptz, soy_yo boolean)
language plpgsql security definer set search_path = '' as $$
declare yo uuid := auth.uid();
begin
  if yo is null then raise exception 'sin_cuenta'; end if;
  return query
  select coalesce(p.apodo, 'Jugador'), a.tipo, a.dato, a.creado, a.user_id = yo
  from public.kurcar_actividad a left join public.perfiles p on p.user_id = a.user_id
  where a.creado > now() - interval '7 days' and (a.user_id = yo or public.kurcar_son_amigos(yo, a.user_id))
  order by a.creado desc limit 60;
end $$;
revoke execute on function public.kurcar_actividad_amigos() from public, anon;
grant execute on function public.kurcar_actividad_amigos() to authenticated;

-- Las victorias en línea las apunta la base de datos sola (nadie se las puede inventar).
create or replace function public.kurcar_actividad_partida()
returns trigger language plpgsql security definer set search_path = '' as $$
declare perdedor uuid;
begin
  if new.ganador is null then return new; end if;
  perdedor := case when new.ganador = new.j1 then new.j2 else new.j1 end;
  insert into public.kurcar_actividad (user_id, tipo, dato)
    values (new.ganador, 'gana', jsonb_build_object('rival', coalesce((select p.apodo from public.perfiles p where p.user_id = perdedor), 'un rival'), 'apuesta', new.apuesta));
  return new;
end $$;
revoke execute on function public.kurcar_actividad_partida() from public, anon, authenticated;
drop trigger if exists kurcar_actividad_partida on public.kurcar_resultados;
create trigger kurcar_actividad_partida after insert on public.kurcar_resultados
  for each row execute function public.kurcar_actividad_partida();

-- ========== REGALOS ==========
-- Cada jugador puede regalar UN cromo repetido al día a un amigo de verdad. Solo cromos de sobre del catálogo
-- (no cazados) y siempre te queda al menos una copia. El amigo lo recibe al momento, aunque no esté conectado.
create table if not exists public.kurcar_regalos (
  id uuid primary key default gen_random_uuid(),
  de uuid not null references auth.users(id) on delete cascade,
  para uuid not null references auth.users(id) on delete cascade,
  carta jsonb not null,
  carta_id text not null,
  dia date not null default (now() at time zone 'Europe/Madrid')::date,
  visto boolean not null default false,
  creado timestamptz not null default now()
);
create unique index if not exists kurcar_regalos_uno_al_dia on public.kurcar_regalos (de, dia);
create index if not exists kurcar_regalos_para on public.kurcar_regalos (para, visto);
alter table public.kurcar_regalos enable row level security;
revoke all on public.kurcar_regalos from anon, authenticated;

create or replace function public.kurcar_regalar(apodo text, carta_id text)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare yo uuid := auth.uid(); otro uuid; c jsonb; quedan int; nueva jsonb; hoy date := (now() at time zone 'Europe/Madrid')::date; rid uuid;
begin
  if yo is null then raise exception 'sin_cuenta'; end if;
  select p.user_id into otro from public.perfiles p where lower(p.apodo) = lower(trim(kurcar_regalar.apodo));
  if otro is null then raise exception 'no_existe'; end if;
  if otro = yo then raise exception 'eres_tu'; end if;
  if not public.kurcar_son_amigos(yo, otro) then raise exception 'no_amigos'; end if;
  if exists (select 1 from public.kurcar_regalos r where r.de = yo and r.dia = hoy) then raise exception 'ya_hoy'; end if;
  delete from public.cartas where user_id = yo and id = kurcar_regalar.carta_id returning datos into c;
  if c is null then raise exception 'no_es_tuya'; end if;
  if c ? 'h' or coalesce(c->>'premio', '') <> 'true' then raise exception 'no_regalable'; end if;
  c := public.kurcar_oficial(c);
  if c is null then raise exception 'no_regalable'; end if;
  -- tiene que ser repetido: después de regalarlo te sigue quedando otro igual
  select count(*) into quedan from public.cartas x where x.user_id = yo and not (x.datos ? 'h') and coalesce(x.datos->>'premio', '') = 'true'
    and trim(coalesce(x.datos->>'marca', '') || ' ' || coalesce(x.datos->>'modelo', '')) = trim(coalesce(c->>'marca', '') || ' ' || coalesce(c->>'modelo', ''));
  if quedan < 1 then raise exception 'no_repetida'; end if;
  nueva := public.kurcar_nueva_carta(otro, c);
  insert into public.kurcar_regalos (de, para, carta, carta_id, dia) values (yo, otro, c, nueva->>'id', hoy) returning id into rid;
  return jsonb_build_object('id', rid, 'carta', c);
end $$;
revoke execute on function public.kurcar_regalar(text, text) from public, anon;
grant execute on function public.kurcar_regalar(text, text) to authenticated;

-- ¿Has regalado ya hoy?
create or replace function public.kurcar_regalo_hoy()
returns boolean language sql stable security definer set search_path = '' as $$
  select exists (select 1 from public.kurcar_regalos r where r.de = auth.uid() and r.dia = (now() at time zone 'Europe/Madrid')::date)
$$;
revoke execute on function public.kurcar_regalo_hoy() from public, anon;
grant execute on function public.kurcar_regalo_hoy() to authenticated;

-- Regalos que te han llegado y aún no has visto (y los marca como vistos).
create or replace function public.kurcar_regalos_nuevos()
returns table (de text, carta jsonb, carta_id text, creado timestamptz)
language plpgsql security definer set search_path = '' as $$
declare yo uuid := auth.uid();
begin
  if yo is null then raise exception 'sin_cuenta'; end if;
  return query
  with v as (update public.kurcar_regalos r set visto = true where r.para = yo and not r.visto returning r.*)
  select coalesce(p.apodo, 'Un amigo'), v.carta, v.carta_id, v.creado
  from v left join public.perfiles p on p.user_id = v.de order by v.creado;
end $$;
revoke execute on function public.kurcar_regalos_nuevos() from public, anon;
grant execute on function public.kurcar_regalos_nuevos() to authenticated;

-- ========== LIGA SEMANAL ==========
-- Divisiones: 1 Bronce, 2 Plata, 3 Oro, 4 Diamante, 5 Leyenda. Cada semana (de lunes a domingo, hora de Madrid)
-- compites en un grupo de hasta 20 jugadores de tu división por la experiencia (XP) ganada esa semana.
-- Al acabar: sube el 30 % de arriba (si ha ganado al menos 500 XP); baja el 30 % de abajo (en grupos de 4 o más)
-- y quien no llegue a 100 XP. El cierre lo hace el primero del grupo que entra la semana siguiente.
create table if not exists public.kurcar_liga (
  user_id uuid primary key references auth.users(id) on delete cascade,
  division int not null default 1 check (division between 1 and 5),
  semana date not null,
  grupo int,
  xp int not null default 0,
  actualizado timestamptz not null default now()
);
create index if not exists kurcar_liga_grupo on public.kurcar_liga (semana, division, grupo);
alter table public.kurcar_liga enable row level security;
revoke all on public.kurcar_liga from anon, authenticated;

create table if not exists public.kurcar_liga_hist (
  user_id uuid not null references auth.users(id) on delete cascade,
  semana date not null,
  division int not null,
  puesto int not null,
  de int not null,
  xp int not null,
  mov int not null,          -- 1 sube, 0 se queda, -1 baja
  visto boolean not null default false,
  primary key (user_id, semana)
);
alter table public.kurcar_liga_hist enable row level security;
revoke all on public.kurcar_liga_hist from anon, authenticated;

create or replace function public.kurcar_liga_semana()
returns date language sql stable set search_path = '' as $$
  select date_trunc('week', (now() at time zone 'Europe/Madrid'))::date
$$;

-- Interna: cierra la semana de un grupo entero (puestos, sube/baja) y pasa a todos a la semana actual.
create or replace function public.kurcar_liga_cerrar(s date, d int, g int)
returns void language plpgsql security definer set search_path = '' as $$
declare n int; sube int; baja int; r record; m int; ahora date := public.kurcar_liga_semana();
begin
  perform pg_advisory_xact_lock(hashtext('kurcar_liga:' || s || ':' || d || ':' || coalesce(g, -1)));
  select count(*) into n from public.kurcar_liga l where l.semana = s and l.division = d and l.grupo is not distinct from g;
  if n = 0 then return; end if;
  sube := ceil(n * 0.3);
  baja := case when n >= 4 then floor(n * 0.3) else 0 end;
  for r in select l.user_id, l.xp, row_number() over (order by l.xp desc, l.actualizado) as puesto
           from public.kurcar_liga l where l.semana = s and l.division = d and l.grupo is not distinct from g loop
    m := 0;
    if g is not null and r.puesto <= sube and r.xp >= 500 and d < 5 then m := 1;
    elsif d > 1 and (r.xp < 100 or r.puesto > n - baja) then m := -1; end if;
    if g is not null then
      insert into public.kurcar_liga_hist (user_id, semana, division, puesto, de, xp, mov)
        values (r.user_id, s, d, r.puesto, n, r.xp, m) on conflict do nothing;
    end if;
    if m = 1 then
      insert into public.kurcar_actividad (user_id, tipo, dato) values (r.user_id, 'liga', jsonb_build_object('n', d + 1));
    end if;
    update public.kurcar_liga set division = d + m, semana = ahora, grupo = null, xp = 0 where user_id = r.user_id;
  end loop;
end $$;
revoke execute on function public.kurcar_liga_cerrar(date, int, int) from public, anon, authenticated;

-- Interna: deja al jugador en la semana actual y con grupo.
create or replace function public.kurcar_liga_preparar(quien uuid)
returns void language plpgsql security definer set search_path = '' as $$
declare f public.kurcar_liga; ahora date := public.kurcar_liga_semana(); g int;
begin
  insert into public.kurcar_liga (user_id, semana) values (quien, ahora) on conflict do nothing;
  select * into f from public.kurcar_liga where user_id = quien;
  if f.semana < ahora then
    perform public.kurcar_liga_cerrar(f.semana, f.division, f.grupo);
    select * into f from public.kurcar_liga where user_id = quien;
  end if;
  if f.grupo is null then
    perform pg_advisory_xact_lock(hashtext('kurcar_liga_grupo:' || ahora || ':' || f.division));
    select l.grupo into g from public.kurcar_liga l where l.semana = ahora and l.division = f.division and l.grupo is not null
      group by l.grupo having count(*) < 20 order by l.grupo limit 1;
    if g is null then
      select coalesce(max(l.grupo), 0) + 1 into g from public.kurcar_liga l where l.semana = ahora and l.division = f.division;
    end if;
    update public.kurcar_liga set grupo = g where user_id = quien;
  end if;
end $$;
revoke execute on function public.kurcar_liga_preparar(uuid) from public, anon, authenticated;

-- La experiencia que gana cada uno (kurcar_guardar_xp, ya limitada a 3000 al día) suma en la liga.
-- La primera vez que se guarda la XP de alguien (la que traía de antes) no cuenta.
create or replace function public.kurcar_liga_xp()
returns trigger language plpgsql security definer set search_path = '' as $$
begin
  if new.xp > old.xp and old.xp > 0 then
    perform public.kurcar_liga_preparar(new.user_id);
    update public.kurcar_liga set xp = xp + (new.xp - old.xp), actualizado = now() where user_id = new.user_id;
  end if;
  return new;
end $$;
revoke execute on function public.kurcar_liga_xp() from public, anon, authenticated;
drop trigger if exists kurcar_liga_xp on public.kurcar_niveles;
create trigger kurcar_liga_xp after update of xp on public.kurcar_niveles
  for each row execute function public.kurcar_liga_xp();

-- Tu liga: división, tu grupo de esta semana y los resultados de semanas pasadas que aún no has visto.
create or replace function public.kurcar_liga_ver()
returns jsonb language plpgsql security definer set search_path = '' as $$
declare yo uuid := auth.uid(); f public.kurcar_liga; grupo jsonb; pend jsonb; n int;
begin
  if yo is null then raise exception 'sin_cuenta'; end if;
  perform public.kurcar_liga_preparar(yo);
  select * into f from public.kurcar_liga where user_id = yo;
  select count(*) into n from public.kurcar_liga l where l.semana = f.semana and l.division = f.division and l.grupo = f.grupo;
  select coalesce(jsonb_agg(jsonb_build_object('apodo', coalesce(p.apodo, 'Jugador'), 'xp', l.xp, 'nivel', coalesce(nv.nivel, 1), 'yo', l.user_id = yo)
           order by l.xp desc, l.actualizado), '[]'::jsonb) into grupo
    from public.kurcar_liga l left join public.perfiles p on p.user_id = l.user_id left join public.kurcar_niveles nv on nv.user_id = l.user_id
    where l.semana = f.semana and l.division = f.division and l.grupo = f.grupo;
  select coalesce(jsonb_agg(jsonb_build_object('semana', h.semana, 'division', h.division, 'puesto', h.puesto, 'de', h.de, 'xp', h.xp, 'mov', h.mov) order by h.semana), '[]'::jsonb)
    into pend from public.kurcar_liga_hist h where h.user_id = yo and not h.visto;
  return jsonb_build_object('division', f.division, 'semana', f.semana, 'grupo', grupo,
    'sube', ceil(n * 0.3), 'baja', case when n >= 4 then floor(n * 0.3) else 0 end, 'pendientes', pend);
end $$;
revoke execute on function public.kurcar_liga_ver() from public, anon;
grant execute on function public.kurcar_liga_ver() to authenticated;

create or replace function public.kurcar_liga_visto(semana date)
returns void language sql security definer set search_path = '' as $$
  update public.kurcar_liga_hist set visto = true where user_id = auth.uid() and kurcar_liga_hist.semana = kurcar_liga_visto.semana
$$;
revoke execute on function public.kurcar_liga_visto(date) from public, anon;
grant execute on function public.kurcar_liga_visto(date) to authenticated;
