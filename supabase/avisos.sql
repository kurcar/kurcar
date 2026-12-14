-- Kurcar: avisos en el móvil (notificaciones "push").
-- Se puede ejecutar varias veces sin error. Va DESPUÉS de intercambios.sql y enlinea.sql.
-- Pegar en Supabase → SQL Editor → Run. Luego crear la función "kurcar-avisos"
-- (supabase/functions/kurcar-avisos/index.ts).
--
-- Cómo funciona:
--  1. El móvil del jugador pide permiso y se apunta (kurcar_push_guardar).
--  2. Cuando alguien mueve en una partida en línea o acepta un cambio, su móvil llama a la
--     función kurcar-avisos, que pregunta aquí a quién hay que avisar y qué decirle
--     (kurcar_aviso_preparar) y le manda el aviso.
--  3. Si el otro jugador está con la partida abierta en la pantalla, no se le avisa (kurcar_push_activo).

-- Móviles apuntados para recibir avisos
create table if not exists public.kurcar_push (
  endpoint text primary key,
  user_id  uuid not null references auth.users(id) on delete cascade,
  p256dh   text not null,
  auth     text not null,
  creado   timestamptz not null default now()
);
create index if not exists kurcar_push_user on public.kurcar_push(user_id);

-- Hasta cuándo el jugador está mirando la partida (no hace falta avisarle)
create table if not exists public.kurcar_push_activo (
  user_id uuid primary key references auth.users(id) on delete cascade,
  hasta   timestamptz not null
);

-- Avisos ya mandados (para no repetir el mismo)
create table if not exists public.kurcar_push_envios (
  clave text primary key,
  t     timestamptz not null default now()
);

-- Las llaves con las que Kurcar firma sus avisos (las crea la función la primera vez).
create table if not exists public.kurcar_push_claves (
  id      int primary key check (id = 1),
  publica text not null,
  privada jsonb not null
);

alter table public.kurcar_push         enable row level security;
alter table public.kurcar_push_activo  enable row level security;
alter table public.kurcar_push_envios  enable row level security;
alter table public.kurcar_push_claves  enable row level security;
revoke all on public.kurcar_push, public.kurcar_push_activo, public.kurcar_push_envios, public.kurcar_push_claves
  from anon, authenticated;

-- ── Lo que puede llamar el jugador ─────────────────────────────────────────

-- Apuntar este móvil (como mucho 5 móviles por jugador: se quita el más antiguo)
create or replace function public.kurcar_push_guardar(endpoint text, p256dh text, auth_key text)
returns void language plpgsql security definer set search_path = public as $$
declare yo uuid := auth.uid();
begin
  if yo is null then raise exception 'sin_cuenta'; end if;
  if endpoint !~ '^https://\S+$' or char_length(endpoint) > 1000 or p256dh !~ '^[A-Za-z0-9_-]{80,100}={0,2}$'
     or auth_key !~ '^[A-Za-z0-9_-]{16,30}={0,2}$' then
    raise exception 'datos_malos';
  end if;
  insert into kurcar_push as k (endpoint, user_id, p256dh, auth) values (endpoint, yo, p256dh, auth_key)
    on conflict on constraint kurcar_push_pkey do update set user_id = yo, p256dh = excluded.p256dh, auth = excluded.auth, creado = now();
  delete from kurcar_push where kurcar_push.endpoint in (
    select k.endpoint from kurcar_push k where k.user_id = yo order by k.creado desc offset 5);
end $$;

-- Dejar de recibir avisos en este móvil
create or replace function public.kurcar_push_quitar(endpoint text)
returns void language sql security definer set search_path = public as $$
  delete from kurcar_push k where k.endpoint = kurcar_push_quitar.endpoint and k.user_id = auth.uid();
$$;

-- "Estoy mirando la partida": durante 45 s no hace falta avisarme
create or replace function public.kurcar_push_activo()
returns void language plpgsql security definer set search_path = public as $$
begin
  if auth.uid() is null then return; end if;
  insert into kurcar_push_activo(user_id, hasta) values (auth.uid(), now() + interval '45 seconds')
    on conflict (user_id) do update set hasta = excluded.hasta;
end $$;

revoke all on function public.kurcar_push_guardar(text, text, text), public.kurcar_push_quitar(text),
  public.kurcar_push_activo() from public, anon;
grant execute on function public.kurcar_push_guardar(text, text, text), public.kurcar_push_quitar(text),
  public.kurcar_push_activo() to authenticated;

-- ── Lo que solo puede llamar la función kurcar-avisos (con la llave de servicio) ──

-- ¿A quién hay que avisar, y qué le decimos? Devuelve null si no hay que avisar a nadie.
--   quien = el jugador que acaba de mover (comprobado por la función)
--   tipo  = 'partida' | 'oferta' | 'regalo';  ref = id de la partida, la oferta o el regalo
create or replace function public.kurcar_aviso_preparar(quien uuid, tipo text, ref uuid)
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  p partidas; o ofertas;
  otro uuid; apodo text; titulo text; texto text; clave text; etiqueta text;
  subs jsonb;
begin
  delete from kurcar_push_envios where t < now() - interval '3 days';
  select coalesce(pf.apodo, 'Tu rival') into apodo from (select 1) x left join perfiles pf on pf.user_id = quien;

  if tipo = 'partida' then
    select * into p from partidas where id = ref;
    if not found or quien not in (p.j1, coalesce(p.j2, p.j1)) then return null; end if;
    otro := case when quien = p.j1 then p.j2 else p.j1 end;
    if otro is null then return null; end if;
    etiqueta := 'partida-' || p.id;
    clave := 'p:' || p.id || ':' || p.estado || ':' || p.bat || ':' || p.duelo;
    if p.estado = 'elegir' then
      if (otro = p.j1 and p.listo1) or (otro = p.j2 and p.listo2) then return null; end if;
      clave := clave || ':' || p.listo1 || p.listo2;
      titulo := case when p.bat <= 1 and not p.listo1 and not p.listo2 then '¡' || apodo || ' se ha unido!' else 'Batalla nueva' end;
      texto := 'Elige tus 5 cartas para la batalla.';
    elsif p.estado = 'atacar' then
      if public.kurcar_partida_atacante(p) <> otro then return null; end if;
      titulo := '¡Te toca atacar!'; texto := apodo || ' te espera en la partida.';
    elsif p.estado = 'defender' then
      if public.kurcar_partida_atacante(p) <> quien then return null; end if;
      titulo := '¡Te toca defender!'; texto := apodo || ' te ha atacado. Elige tu carta.';
    elsif p.estado = 'botin' then
      if p.ganador is distinct from otro then return null; end if;
      titulo := '¡Has ganado!'; texto := 'Elige qué carta te llevas de ' || apodo || '.';
    elsif p.estado = 'terminada' then
      titulo := 'Partida terminada';
      texto := case
        when p.ganador = otro and p.fin = 'abandono' then apodo || ' ha abandonado. ¡Ganas tú!'
        when p.ganador = otro then '¡Has ganado a ' || apodo || '!'
        when p.ganador = quien then apodo || ' te ha ganado esta vez.'
        else 'Empate con ' || apodo || '.' end;
    else
      return null;
    end if;
    -- si está mirando la partida en la pantalla, ya lo ve: no se le avisa
    -- (salvo que haya terminado, que eso sí conviene saberlo)
    if p.estado <> 'terminada' and exists (select 1 from kurcar_push_activo a where a.user_id = otro and a.hasta > now()) then
      return null;
    end if;

  elsif tipo = 'oferta' then
    select * into o from ofertas where id = ref;
    if not found or o.estado <> 'cerrada' or o.comprador is distinct from quien then return null; end if;
    otro := o.autor;
    etiqueta := 'oferta-' || o.id;
    clave := 'o:' || o.id;
    titulo := '¡Cambio hecho!';
    texto := apodo || ' ha aceptado tu oferta del mercadillo. Ya tienes tu carta nueva.';
  elsif tipo = 'regalo' and to_regclass('public.kurcar_regalos') is not null then
    -- regalo de un amigo (supabase/social.sql)
    execute 'select para from public.kurcar_regalos where id = $1 and de = $2' into otro using ref, quien;
    if otro is null then return null; end if;
    etiqueta := 'regalo-' || ref;
    clave := 'r:' || ref;
    titulo := '🎁 ¡Tienes un regalo!';
    texto := apodo || ' te ha regalado un cromo. Abre Kurcar para verlo.';
  else
    return null;
  end if;

  select coalesce(jsonb_agg(jsonb_build_object('endpoint', k.endpoint, 'p256dh', k.p256dh, 'auth', k.auth)), '[]'::jsonb)
    into subs from kurcar_push k where k.user_id = otro;
  if jsonb_array_length(subs) = 0 then return null; end if;

  insert into kurcar_push_envios(clave) values (clave) on conflict do nothing;
  if not found then return null; end if;

  return jsonb_build_object('titulo', titulo, 'texto', texto, 'etiqueta', etiqueta, 'subs', subs);
end $$;

-- Quitar un móvil que ya no existe (el servicio de avisos dice 404/410)
create or replace function public.kurcar_push_borrar(endpoint text)
returns void language sql security definer set search_path = public as $$
  delete from kurcar_push k where k.endpoint = kurcar_push_borrar.endpoint;
$$;

-- Llaves de firma: leer, o guardar las primeras (si ya hay, se quedan las que había)
create or replace function public.kurcar_push_llaves(publica text default null, privada jsonb default null)
returns jsonb language plpgsql security definer set search_path = public as $$
declare r kurcar_push_claves;
begin
  if publica is not null and privada is not null then
    insert into kurcar_push_claves(id, publica, privada) values (1, publica, privada) on conflict (id) do nothing;
  end if;
  select * into r from kurcar_push_claves where id = 1;
  if not found then return null; end if;
  return jsonb_build_object('publica', r.publica, 'privada', r.privada);
end $$;

revoke all on function public.kurcar_aviso_preparar(uuid, text, uuid), public.kurcar_push_borrar(text),
  public.kurcar_push_llaves(text, jsonb) from public, anon, authenticated;
grant execute on function public.kurcar_aviso_preparar(uuid, text, uuid), public.kurcar_push_borrar(text),
  public.kurcar_push_llaves(text, jsonb) to service_role;
