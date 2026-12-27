-- KURCAR: "Rey del barrio" (27-12-2026, idea sacada de CarDex y aprobada por Pedro).
-- Cada semana (de lunes a domingo, hora de Madrid), en cada zona de caza manda quien haya cazado
-- el coche MÁS RARO (empate: más caballos; si siguen empatados, el que lo cazó antes).
-- Quien sea rey de alguna zona al acabar la semana gana un sobre de bronce (lo da la app, una vez por semana).
-- Se puede ejecutar varias veces sin error. Va después de esquema.sql e intercambios.sql (apodos).
-- Pegar en Supabase → SQL Editor → New query → Run.

create table if not exists public.kurcar_coronas (
  semana date not null,
  zona text not null check (char_length(zona) between 1 and 40),
  user_id uuid not null references auth.users(id) on delete cascade,
  carta_id text not null,
  puntos int not null,
  marca text, modelo text, rareza text,
  cazada timestamptz not null,
  primary key (semana, zona, user_id)
);
create index if not exists kurcar_coronas_zona on public.kurcar_coronas (semana, zona, puntos desc, cazada);
alter table public.kurcar_coronas enable row level security;
-- sin políticas: solo se toca a través de las funciones de abajo
revoke all on public.kurcar_coronas from anon, authenticated;

create or replace function public.kurcar_semana() returns date language sql stable set search_path = '' as $$
  select date_trunc('week', (now() at time zone 'Europe/Madrid'))::date
$$;

-- zona de una carta: la del distrito de Madrid, o el pueblo si se cazó fuera de Madrid con ubicación
create or replace function public.kurcar_zona_de(d jsonb) returns text language sql immutable set search_path = '' as $$
  select nullif(left(trim(regexp_replace(
    case when coalesce(d->>'zona','') in ('', 'Fuera de Madrid') and coalesce(d->>'lugar','') <> ''
         then regexp_replace(d->>'lugar', '^.*,\s*', '')
         else coalesce(d->>'zona','') end, '[<>"`]', '', 'g')), 40), '')
$$;

-- La app la llama tras cada caza. Lee la carta de la nube (tiene que ser tuya, cazada esta semana)
-- y la apunta si es tu mejor coche de esa zona. Devuelve si ahora eres el rey y a quién has destronado.
create or replace function public.kurcar_corona_apuntar(carta text)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare
  yo uuid := auth.uid(); d jsonb; z text; sem date := public.kurcar_semana(); cuando timestamptz; pts int;
  rey_antes uuid; rey_ahora uuid; nombre text;
begin
  if yo is null then raise exception 'sin_cuenta'; end if;
  select c.datos into d from public.cartas c where c.user_id = yo and c.id = left(carta, 60);
  if d is null or not (d ? 'h') or coalesce(d->>'premio','') in ('true','1') then return jsonb_build_object('ok', false); end if;
  z := public.kurcar_zona_de(d);
  if z is null then return jsonb_build_object('ok', false); end if;
  begin cuando := to_timestamp((d->>'t')::bigint / 1000.0); exception when others then return jsonb_build_object('ok', false); end;
  if cuando > now() + interval '10 minutes' or date_trunc('week', (cuando at time zone 'Europe/Madrid'))::date <> sem then
    return jsonb_build_object('ok', false);
  end if;
  pts := (case d->>'rareza' when 'legendaria' then 4 when 'epica' then 3 when 'rara' then 2 else 1 end) * 10000
         + least(greatest(coalesce((d->>'cv')::numeric, 0), 0), 2000)::int;

  select k.user_id into rey_antes from public.kurcar_coronas k where k.semana = sem and k.zona = z order by k.puntos desc, k.cazada limit 1;

  insert into public.kurcar_coronas as k (semana, zona, user_id, carta_id, puntos, marca, modelo, rareza, cazada)
  values (sem, z, yo, left(carta, 60), pts, left(d->>'marca', 40), left(d->>'modelo', 40), left(d->>'rareza', 12), cuando)
  on conflict (semana, zona, user_id) do update
    set carta_id = excluded.carta_id, puntos = excluded.puntos, marca = excluded.marca, modelo = excluded.modelo,
        rareza = excluded.rareza, cazada = excluded.cazada
    where excluded.puntos > k.puntos;

  select k.user_id into rey_ahora from public.kurcar_coronas k where k.semana = sem and k.zona = z order by k.puntos desc, k.cazada limit 1;
  if rey_antes is not null and rey_antes <> yo then select p.apodo into nombre from public.perfiles p where p.user_id = rey_antes; end if;
  -- los amigos lo ven en su actividad (si está instalado social.sql)
  if rey_ahora = yo and rey_antes is distinct from yo and to_regclass('public.kurcar_actividad') is not null then
    execute 'insert into public.kurcar_actividad (user_id, tipo, dato) values ($1, ''corona'', $2)'
      using yo, jsonb_strip_nulls(jsonb_build_object('zona', z, 'de', nombre));
  end if;
  return jsonb_build_object('ok', true, 'zona', z, 'rey', rey_ahora = yo,
    'nuevo', rey_ahora = yo and rey_antes is distinct from yo,
    'destronado', case when rey_ahora = yo and rey_antes is not null and rey_antes <> yo then coalesce(nombre, 'otro jugador') end);
end $$;
revoke execute on function public.kurcar_corona_apuntar(text) from public, anon;
grant execute on function public.kurcar_corona_apuntar(text) to authenticated;

-- Los reyes de esta semana (una fila por zona) y cuántas zonas ganaste la semana pasada.
-- Solo apodo, coche y rareza: nunca fotos, lugar exacto ni email.
create or replace function public.kurcar_coronas_ver()
returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare yo uuid := auth.uid(); sem date := public.kurcar_semana(); res jsonb;
begin
  if yo is null then raise exception 'sin_cuenta'; end if;
  with reyes as (
    select distinct on (k.zona) k.zona, k.user_id, k.marca, k.modelo, k.rareza, k.puntos, k.cazada
    from public.kurcar_coronas k where k.semana = sem
    order by k.zona, k.puntos desc, k.cazada
  ), cuantos as (
    select k.zona, count(*) n from public.kurcar_coronas k where k.semana = sem group by k.zona
  ), pasada as (
    select distinct on (k.zona) k.zona, k.user_id from public.kurcar_coronas k where k.semana = sem - 7
    order by k.zona, k.puntos desc, k.cazada
  )
  select jsonb_build_object(
    'semana', sem,
    'reyes', coalesce((select jsonb_agg(jsonb_build_object(
        'zona', r.zona, 'apodo', coalesce(p.apodo, 'Sin apodo'), 'yo', r.user_id = yo,
        'marca', r.marca, 'modelo', r.modelo, 'rareza', r.rareza, 'cv', r.puntos % 10000,
        'jugadores', (select c.n from cuantos c where c.zona = r.zona))
      order by r.puntos desc, r.cazada)
      from reyes r left join public.perfiles p on p.user_id = r.user_id), '[]'::jsonb),
    'mias', coalesce((select jsonb_agg(jsonb_build_object('zona', k.zona, 'marca', k.marca, 'modelo', k.modelo, 'rareza', k.rareza))
      from public.kurcar_coronas k where k.semana = sem and k.user_id = yo), '[]'::jsonb),
    'pasada', jsonb_build_object('semana', sem - 7,
      'zonas', coalesce((select jsonb_agg(ps.zona order by ps.zona) from pasada ps where ps.user_id = yo), '[]'::jsonb))
  ) into res;
  return res;
end $$;
revoke execute on function public.kurcar_coronas_ver() from public, anon;
grant execute on function public.kurcar_coronas_ver() to authenticated;

-- limpieza: las coronas de hace más de 8 semanas no sirven
delete from public.kurcar_coronas where semana < public.kurcar_semana() - 56;
