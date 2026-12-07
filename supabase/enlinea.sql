-- KURCAR: jugar en línea contra otra persona (cada uno en su móvil).
-- Se puede ejecutar varias veces sin error. ANTES: esquema.sql, catalogo.sql e intercambios.sql (apodos).
--
-- Cómo funciona: uno crea la partida y le sale un código de 4 letras; el otro lo escribe y entra.
-- Las cartas escondidas y el resultado de cada duelo los guarda y decide Supabase, no el móvil:
-- así nadie puede ver las cartas del otro ni trucar quién gana.
-- Reglas: batallas de 5 duelos, se va turnando el ataque, gana quien llegue a 2 batallas (máx. 5).
-- Apuestas (decide quien crea la partida): 'normal' = amistosa; 'muerte' = el ganador elige UNA carta de las
-- que ha jugado el perdedor y se la queda; 'extremo' = el ganador se queda TODAS las que jugó el perdedor.
-- Quien abandona (o deja de jugar más de 3 minutos y el otro reclama) pierde, y también sus cartas.

-- ========== LO QUE SE USA DEL MERCADILLO ==========
-- (Copia de catalogo.sql e intercambios.sql, por si en Supabase hay una versión antigua sin ellas.)
create table if not exists public.kurcar_catalogo (
  clave text primary key,   -- "Marca Modelo"
  datos jsonb not null
);
alter table public.kurcar_catalogo enable row level security;
revoke all on public.kurcar_catalogo from anon, authenticated;   -- solo lo leen las operaciones del mercadillo

-- Interna: deja en una carta SOLO los datos normales (marca, modelo, CV...). Los textos pierden los
-- caracteres < > " ` (con ellos se podría colar código) y se recortan; los números tienen que ser números.
-- Así nadie puede pasar a otro jugador una carta con código escondido o con datos enormes.
create or replace function public.kurcar_limpia(carta jsonb)
returns jsonb language plpgsql immutable set search_path = '' as $$
declare r jsonb := '{}'::jsonb; k text; v jsonb;
begin
  if carta is null or jsonb_typeof(carta) <> 'object' then return '{}'::jsonb; end if;
  foreach k in array array['marca','modelo','pais','tipo','rareza','frase','color'] loop
    v := carta -> k;
    if v is not null and jsonb_typeof(v) = 'string' then
      r := r || jsonb_build_object(k, left(regexp_replace(v #>> '{}', '[<>"`]', '', 'g'), case when k = 'frase' then 160 else 40 end));
    end if;
  end loop;
  foreach k in array array['anio','cv','cc','cilindros','velocidad','aceleracion','peso','consumo','mito','precio'] loop
    v := carta -> k;
    if v is not null and jsonb_typeof(v) = 'number' then r := r || jsonb_build_object(k, v); end if;
  end loop;
  return r;
end $$;

-- Interna: busca la carta en el catálogo oficial (supabase/catalogo.sql) y devuelve sus datos de verdad,
-- o null si no es una carta real del juego. Así nadie puede cambiar cartas inventadas o con datos trucados.
create or replace function public.kurcar_oficial(carta jsonb)
returns jsonb language sql stable set search_path = '' as $$
  select datos from public.kurcar_catalogo
  where clave = trim(coalesce(carta->>'marca', '') || ' ' || coalesce(carta->>'modelo', ''))
$$;

revoke execute on function public.kurcar_limpia(jsonb) from public, anon, authenticated;
revoke execute on function public.kurcar_oficial(jsonb) from public, anon, authenticated;

-- ========== TABLAS ==========
create table if not exists public.partidas (
  id uuid primary key default gen_random_uuid(),
  codigo text not null,
  j1 uuid not null references auth.users(id) on delete cascade,
  j2 uuid references auth.users(id) on delete cascade,
  estado text not null default 'esperando'
    check (estado in ('esperando', 'elegir', 'atacar', 'defender', 'terminada')),
  bat int not null default 0,          -- batalla en juego (1, 2, 3...)
  duelo int not null default 0,        -- duelos ya jugados en esta batalla (0 a 5)
  gb1 int not null default 0,          -- batallas ganadas por j1
  gb2 int not null default 0,          -- batallas ganadas por j2
  gd1 int not null default 0,          -- duelos ganados por j1 en esta batalla
  gd2 int not null default 0,          -- duelos ganados por j2 en esta batalla
  listo1 boolean not null default false,  -- j1 ya eligió sus 5 cartas de esta batalla
  listo2 boolean not null default false,
  reto jsonb,                          -- {stat, dir} del duelo en marcha (la carta del atacante es secreta)
  historial jsonb not null default '[]'::jsonb,   -- duelos ya destapados
  ganador uuid,                        -- null = empate o sin terminar
  fin text,                            -- 'normal' | 'abandono'
  creada timestamptz not null default now(),
  actualizado timestamptz not null default now()
);
alter table public.partidas add column if not exists apuesta text not null default 'normal';
alter table public.partidas add column if not exists botin jsonb not null default '[]'::jsonb;          -- cartas que han cambiado de dueño
alter table public.partidas add column if not exists botin_opciones jsonb not null default '[]'::jsonb; -- a muerte: entre cuáles elige el ganador
alter table public.partidas drop constraint if exists partidas_estado_check;
alter table public.partidas add constraint partidas_estado_check
  check (estado in ('esperando', 'elegir', 'atacar', 'defender', 'botin', 'terminada'));
alter table public.partidas drop constraint if exists partidas_apuesta_check;
alter table public.partidas add constraint partidas_apuesta_check check (apuesta in ('normal', 'muerte', 'extremo'));
create unique index if not exists partidas_codigo_vivo on public.partidas (codigo) where estado <> 'terminada';
create index if not exists partidas_j1 on public.partidas (j1);
create index if not exists partidas_j2 on public.partidas (j2);

-- Lo secreto de cada jugador: su mano y la carta con la que ataca. Solo la ve él.
create table if not exists public.partida_secretos (
  partida uuid not null references public.partidas(id) on delete cascade,
  jugador uuid not null references auth.users(id) on delete cascade,
  bat int not null default 0,          -- batalla de esta mano
  mano jsonb not null default '[]'::jsonb,
  jugadas text[] not null default '{}',
  usadas text[] not null default '{}', -- cartas usadas en batallas anteriores
  carta_actual jsonb,
  primary key (partida, jugador)
);

alter table public.partidas enable row level security;
alter table public.partida_secretos enable row level security;
revoke all on public.partidas, public.partida_secretos from anon, authenticated;
grant select on public.partidas, public.partida_secretos to authenticated;

drop policy if exists "ver mis partidas" on public.partidas;
create policy "ver mis partidas" on public.partidas for select to authenticated
  using ((select auth.uid()) in (j1, j2));
drop policy if exists "ver mis secretos" on public.partida_secretos;
create policy "ver mis secretos" on public.partida_secretos for select to authenticated
  using (jugador = (select auth.uid()));
-- No hay reglas para escribir: todo se hace con las operaciones de abajo.

-- ========== OPERACIONES ==========

-- Interna: los datos de una carta para jugar. Si es del catálogo, los oficiales; si es cazada, los suyos
-- limpios y con los números dentro de lo razonable (así nadie se pone 99999 CV).
create or replace function public.kurcar_partida_carta(datos jsonb)
returns jsonb language plpgsql stable set search_path = '' as $$
declare c jsonb; r jsonb; k text; v numeric; lo numeric; hi numeric;
begin
  c := coalesce(public.kurcar_oficial(datos), public.kurcar_limpia(datos));
  r := c - array['anio','cv','cc','cilindros','velocidad','aceleracion','peso','consumo','precio'];
  foreach k in array array['anio','cv','cc','cilindros','velocidad','aceleracion','peso','consumo','precio'] loop
    if jsonb_typeof(c -> k) = 'number' then
      v := (c ->> k)::numeric;
      select a, b into lo, hi from (values
        ('anio', 1885, 2030), ('cv', 1, 2000), ('cc', 0, 10000), ('cilindros', 0, 16),
        ('velocidad', 20, 500), ('aceleracion', 1.5, 60), ('peso', 300, 5000),
        ('consumo', 0, 40), ('precio', 0, 50000000)) t(n, a, b) where n = k;
      r := r || jsonb_build_object(k, least(greatest(v, lo), hi));
    end if;
  end loop;
  return r || jsonb_build_object('id', datos ->> 'id');
end $$;

-- Interna: quién ataca ahora (la batalla impar empieza j1, la par j2; y se van turnando).
create or replace function public.kurcar_partida_atacante(p public.partidas)
returns uuid language sql immutable set search_path = '' as $$
  select case when ((p.bat % 2 = 1) = (p.duelo % 2 = 0)) then p.j1 else p.j2 end
$$;

-- Interna: pasa una carta de un jugador a otro (con id nuevo). Si es del catálogo lleva los datos oficiales;
-- si es cazada, sus datos limpios y su foto (solo si es una foto de verdad). Devuelve la carta sin foto, o null
-- si ya no estaba o el ganador tiene el garaje lleno.
create or replace function public.kurcar_partida_mover(de uuid, a uuid, carta_id text)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare d jsonb; c jsonb; n int; nid text;
begin
  select datos into d from public.cartas where user_id = de and id = carta_id for update;
  if not found then return null; end if;
  c := coalesce(public.kurcar_oficial(d), public.kurcar_limpia(d));
  select count(*) into n from public.cartas where user_id = a and (datos->>'premio') = 'true';
  nid := 'w' || replace(gen_random_uuid()::text, '-', '');
  begin
    insert into public.cartas (user_id, id, datos) values (a, nid, c || jsonb_build_object(
      'id', nid, 't', (extract(epoch from clock_timestamp()) * 1000)::bigint, 'premio', true, 'code', 'P' || (n + 1))
      || case when (d->>'foto') ~ '^data:image/(jpeg|png|webp);base64,[A-Za-z0-9+/=]+$'
              then jsonb_build_object('foto', d->'foto') else '{}'::jsonb end);
  exception when others then return null;
  end;
  delete from public.cartas where user_id = de and id = carta_id;
  return c || jsonb_build_object('id', nid);
end $$;

-- Interna: termina la partida y reparte las cartas según la apuesta.
create or replace function public.kurcar_partida_cerrar(partida_id uuid, gana uuid, como text)
returns void language plpgsql security definer set search_path = '' as $$
declare p public.partidas; pierde uuid; ids text[]; x text; c jsonb; lista jsonb := '[]'::jsonb;
begin
  select * into p from public.partidas where id = partida_id;
  pierde := case when gana is null or p.j2 is null then null when gana = p.j1 then p.j2 else p.j1 end;
  if pierde is not null and p.apuesta <> 'normal' then
    select usadas into ids from public.partida_secretos where partida = p.id and jugador = pierde;
    if p.apuesta = 'extremo' then
      foreach x in array coalesce(ids, '{}') loop
        c := public.kurcar_partida_mover(pierde, gana, x);
        if c is not null then lista := lista || c; end if;
      end loop;
      update public.partidas set estado = 'terminada', ganador = gana, fin = como, botin = lista, actualizado = now() where id = p.id;
      return;
    end if;
    -- a muerte: el ganador elige una de las que siguen en el garaje del perdedor
    select coalesce(jsonb_agg(public.kurcar_partida_carta(k.datos || jsonb_build_object('id', k.id))), '[]'::jsonb) into lista
      from public.cartas k where k.user_id = pierde and k.id = any(coalesce(ids, '{}'));
    if jsonb_array_length(lista) > 0 then
      update public.partidas set estado = 'botin', ganador = gana, fin = como, botin_opciones = lista, actualizado = now() where id = p.id;
      return;
    end if;
  end if;
  update public.partidas set estado = 'terminada', ganador = gana, fin = como, actualizado = now() where id = p.id;
end $$;

-- Interna: ¿tiene este jugador una partida a medias? (las que esperan rival no cuentan)
create or replace function public.kurcar_partida_a_medias(yo uuid)
returns boolean language sql stable set search_path = '' as $$
  select exists (select 1 from public.partidas where yo in (j1, j2)
    and (estado in ('elegir', 'atacar', 'defender') or (estado = 'botin' and ganador = yo)))
$$;

drop function if exists public.kurcar_partida_crear();
drop function if exists public.kurcar_partida_unirse(text);

-- Crear partida: devuelve {id, codigo}. Hace falta tener apodo (el del mercadillo).
create or replace function public.kurcar_partida_crear(apuesta text default 'normal')
returns jsonb language plpgsql security definer set search_path = '' as $$
declare yo uuid := auth.uid(); cod text; nid uuid; i int := 0;
  letras text := 'ABCDEFGHJKLMNPQRSTUVWXYZ';
begin
  if yo is null then raise exception 'sin_cuenta'; end if;
  if not exists (select 1 from public.perfiles where user_id = yo) then raise exception 'sin_apodo'; end if;
  if apuesta not in ('normal', 'muerte', 'extremo') then raise exception 'apuesta_rara'; end if;
  if public.kurcar_partida_a_medias(yo) then raise exception 'tienes_partida'; end if;
  if (select count(*) from public.cartas where user_id = yo) < 5 then raise exception 'pocas_cartas'; end if;
  -- limpieza: partidas viejas de todos y las mías que esperaban rival
  delete from public.partidas where actualizado < now() - interval '2 days';
  update public.partidas set estado = 'terminada', fin = 'abandono', actualizado = now()
    where estado = 'esperando' and j1 = yo;
  loop
    i := i + 1;
    cod := '';
    for n in 1..4 loop cod := cod || substr(letras, 1 + floor(random() * length(letras))::int, 1); end loop;
    begin
      insert into public.partidas (codigo, j1, apuesta) values (cod, yo, kurcar_partida_crear.apuesta) returning id into nid;
      exit;
    exception when unique_violation then
      if i > 20 then raise exception 'sin_codigo'; end if;
    end;
  end loop;
  insert into public.partida_secretos (partida, jugador) values (nid, yo);
  return jsonb_build_object('id', nid, 'codigo', cod);
end $$;

-- Unirse con el código: devuelve el id de la partida. Si la partida es con apuesta, hay que aceptarla
-- (acepto = 'muerte' o 'extremo'); si no, avisa con el error 'apuesta:<modo>'.
create or replace function public.kurcar_partida_unirse(cod text, acepto text default null)
returns uuid language plpgsql security definer set search_path = '' as $$
declare yo uuid := auth.uid(); p public.partidas;
begin
  if yo is null then raise exception 'sin_cuenta'; end if;
  if not exists (select 1 from public.perfiles where user_id = yo) then raise exception 'sin_apodo'; end if;
  select * into p from public.partidas
    where codigo = upper(trim(cod)) and estado <> 'terminada' for update;
  if not found then raise exception 'no_existe'; end if;
  if p.j1 = yo or p.j2 = yo then return p.id; end if;            -- ya estaba dentro
  if p.j2 is not null then raise exception 'llena'; end if;
  if p.apuesta <> 'normal' and coalesce(acepto, '') <> p.apuesta then raise exception 'apuesta:%', p.apuesta; end if;
  if public.kurcar_partida_a_medias(yo) then raise exception 'tienes_partida'; end if;
  if (select count(*) from public.cartas where user_id = yo) < 5 then raise exception 'pocas_cartas'; end if;
  update public.partidas set estado = 'terminada', fin = 'abandono', actualizado = now()
    where estado = 'esperando' and j1 = yo;
  update public.partidas set j2 = yo, estado = 'elegir', bat = 1, actualizado = now() where id = p.id;
  insert into public.partida_secretos (partida, jugador) values (p.id, yo) on conflict do nothing;
  return p.id;
end $$;

-- Elegir las 5 cartas de la batalla (ids de cartas de MI colección).
create or replace function public.kurcar_partida_mano(partida_id uuid, ids text[])
returns jsonb language plpgsql security definer set search_path = '' as $$
declare yo uuid := auth.uid(); p public.partidas; s public.partida_secretos; m jsonb;
begin
  select * into p from public.partidas where id = partida_id and yo in (j1, j2) for update;
  if not found then raise exception 'no_existe'; end if;
  if p.estado <> 'elegir' then raise exception 'no_toca'; end if;
  if (p.j1 = yo and p.listo1) or (p.j2 = yo and p.listo2) then raise exception 'ya_elegida'; end if;
  if ids is null or cardinality(ids) <> 5 or (select count(distinct x) from unnest(ids) x) <> 5 then
    raise exception 'cinco_cartas'; end if;
  select coalesce(jsonb_agg(public.kurcar_partida_carta(c.datos || jsonb_build_object('id', c.id))
           order by array_position(ids, c.id)), '[]'::jsonb)
    into m from public.cartas c where c.user_id = yo and c.id = any(ids);
  if jsonb_array_length(m) <> 5 then raise exception 'cartas_no_tuyas'; end if;
  update public.partida_secretos set mano = m, bat = p.bat, jugadas = '{}', carta_actual = null,
    usadas = (select array(select distinct x from unnest(usadas || ids) x))
    where partida = p.id and jugador = yo;
  if p.j1 = yo then p.listo1 := true; else p.listo2 := true; end if;
  update public.partidas set listo1 = p.listo1, listo2 = p.listo2,
    estado = case when p.listo1 and p.listo2 then 'atacar' else 'elegir' end, actualizado = now()
    where id = p.id;
  return m;
end $$;

-- Atacar: carta (secreta), característica y "mas"/"menos".
create or replace function public.kurcar_partida_atacar(partida_id uuid, carta_id text, stat text, dir text)
returns void language plpgsql security definer set search_path = '' as $$
declare yo uuid := auth.uid(); p public.partidas; s public.partida_secretos; c jsonb;
begin
  select * into p from public.partidas where id = partida_id and yo in (j1, j2) for update;
  if not found then raise exception 'no_existe'; end if;
  if p.estado <> 'atacar' or public.kurcar_partida_atacante(p) <> yo then raise exception 'no_toca'; end if;
  if stat not in ('anio','cv','cc','cilindros','velocidad','aceleracion','peso','consumo','precio')
     or dir not in ('mas', 'menos') then raise exception 'reto_raro'; end if;
  select * into s from public.partida_secretos where partida = p.id and jugador = yo;
  if carta_id = any(s.jugadas) then raise exception 'ya_jugada'; end if;
  select x into c from jsonb_array_elements(s.mano) x where x ->> 'id' = carta_id;
  if c is null then raise exception 'no_en_mano'; end if;
  update public.partida_secretos set carta_actual = c where partida = p.id and jugador = yo;
  update public.partidas set estado = 'defender', reto = jsonb_build_object('stat', stat, 'dir', dir),
    actualizado = now() where id = p.id;
end $$;

-- Defender: elige carta, Supabase destapa y apunta quién gana el duelo (y la batalla y la partida).
create or replace function public.kurcar_partida_defender(partida_id uuid, carta_id text)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare yo uuid := auth.uid(); p public.partidas; sd public.partida_secretos; sa public.partida_secretos;
  atac uuid; cd jsonb; ca jsonb; st text; dr text; va numeric; vd numeric; g text; ent jsonb;
  c1 jsonb; c2 jsonb; fin_bat boolean; fin_part boolean;
begin
  select * into p from public.partidas where id = partida_id and yo in (j1, j2) for update;
  if not found then raise exception 'no_existe'; end if;
  atac := public.kurcar_partida_atacante(p);
  if p.estado <> 'defender' or atac = yo then raise exception 'no_toca'; end if;
  select * into sd from public.partida_secretos where partida = p.id and jugador = yo;
  select * into sa from public.partida_secretos where partida = p.id and jugador = atac;
  if carta_id = any(sd.jugadas) then raise exception 'ya_jugada'; end if;
  select x into cd from jsonb_array_elements(sd.mano) x where x ->> 'id' = carta_id;
  if cd is null then raise exception 'no_en_mano'; end if;
  ca := sa.carta_actual;
  st := p.reto ->> 'stat'; dr := p.reto ->> 'dir';
  va := coalesce((ca ->> st)::numeric, 0); vd := coalesce((cd ->> st)::numeric, 0);
  if va = vd then g := 'empate';
  elsif (dr = 'mas') = (va > vd) then g := case when atac = p.j1 then 'j1' else 'j2' end;
  else g := case when atac = p.j1 then 'j2' else 'j1' end; end if;
  if atac = p.j1 then c1 := ca; c2 := cd; else c1 := cd; c2 := ca; end if;
  ent := jsonb_build_object('bat', p.bat, 'duelo', p.duelo + 1, 'ataca', case when atac = p.j1 then 'j1' else 'j2' end,
    'stat', st, 'dir', dr, 'c1', c1, 'c2', c2, 'gana', g);
  update public.partida_secretos set jugadas = jugadas || (ca ->> 'id'), carta_actual = null
    where partida = p.id and jugador = atac;
  update public.partida_secretos set jugadas = jugadas || carta_id where partida = p.id and jugador = yo;
  p.duelo := p.duelo + 1;
  if g = 'j1' then p.gd1 := p.gd1 + 1; elsif g = 'j2' then p.gd2 := p.gd2 + 1; end if;
  fin_bat := p.duelo >= 5; fin_part := false;
  if fin_bat then
    if p.gd1 > p.gd2 then p.gb1 := p.gb1 + 1; elsif p.gd2 > p.gd1 then p.gb2 := p.gb2 + 1; end if;
    fin_part := p.gb1 >= 2 or p.gb2 >= 2 or p.bat >= 5;
  end if;
  update public.partidas set historial = historial || ent, reto = null, duelo = case when fin_bat then 0 else p.duelo end,
    gd1 = case when fin_bat then 0 else p.gd1 end, gd2 = case when fin_bat then 0 else p.gd2 end,
    gb1 = p.gb1, gb2 = p.gb2,
    bat = case when fin_bat and not fin_part then p.bat + 1 else p.bat end,
    listo1 = case when fin_bat then false else listo1 end, listo2 = case when fin_bat then false else listo2 end,
    estado = case when fin_part then 'terminada' when fin_bat then 'elegir' else 'atacar' end,
    actualizado = now()
    where id = p.id;
  if fin_part then
    perform public.kurcar_partida_cerrar(p.id, case when p.gb1 > p.gb2 then p.j1 when p.gb2 > p.gb1 then p.j2 else null end, 'normal');
  end if;
  return ent;
end $$;

-- Abandonar: la partida termina y gana el otro (y se lleva lo que diga la apuesta).
create or replace function public.kurcar_partida_abandonar(partida_id uuid)
returns void language plpgsql security definer set search_path = '' as $$
declare yo uuid := auth.uid(); p public.partidas;
begin
  select * into p from public.partidas where id = partida_id and yo in (j1, j2) for update;
  if not found or p.estado in ('terminada', 'botin') then return; end if;
  if p.j2 is null then
    update public.partidas set estado = 'terminada', fin = 'abandono', actualizado = now() where id = p.id;
    return;
  end if;
  perform public.kurcar_partida_cerrar(p.id, case when p.j1 = yo then p.j2 else p.j1 end, 'abandono');
end $$;

-- Reclamar: si el rival lleva más de 3 minutos sin jugar cuando le toca, ganas tú (como si abandonara).
create or replace function public.kurcar_partida_reclamar(partida_id uuid)
returns void language plpgsql security definer set search_path = '' as $$
declare yo uuid := auth.uid(); p public.partidas; otro uuid; le_toca boolean;
begin
  select * into p from public.partidas where id = partida_id and yo in (j1, j2) for update;
  if not found or p.j2 is null then raise exception 'no_existe'; end if;
  otro := case when p.j1 = yo then p.j2 else p.j1 end;
  le_toca := case p.estado
    when 'elegir' then (case when otro = p.j1 then not p.listo1 else not p.listo2 end)
                   and (case when yo = p.j1 then p.listo1 else p.listo2 end)
    when 'atacar' then public.kurcar_partida_atacante(p) = otro
    when 'defender' then public.kurcar_partida_atacante(p) = yo
    else false end;
  if not le_toca then raise exception 'no_toca'; end if;
  if p.actualizado > now() - interval '3 minutes' then raise exception 'aun_no'; end if;
  perform public.kurcar_partida_cerrar(p.id, yo, 'abandono');
end $$;

-- A muerte: el ganador elige la carta que se queda.
create or replace function public.kurcar_partida_botin(partida_id uuid, carta_id text)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare yo uuid := auth.uid(); p public.partidas; pierde uuid; c jsonb;
begin
  select * into p from public.partidas where id = partida_id and ganador = yo for update;
  if not found or p.estado <> 'botin' then raise exception 'no_toca'; end if;
  if not exists (select 1 from jsonb_array_elements(p.botin_opciones) x where x->>'id' = carta_id) then raise exception 'no_en_mano'; end if;
  pierde := case when p.j1 = yo then p.j2 else p.j1 end;
  c := public.kurcar_partida_mover(pierde, yo, carta_id);
  update public.partidas set estado = 'terminada', botin = case when c is null then '[]'::jsonb else jsonb_build_array(c) end,
    actualizado = now() where id = p.id;
  return c;
end $$;

revoke execute on function public.kurcar_partida_carta(jsonb) from public, anon, authenticated;
revoke execute on function public.kurcar_partida_atacante(public.partidas) from public, anon, authenticated;
revoke execute on function public.kurcar_partida_mover(uuid, uuid, text) from public, anon, authenticated;
revoke execute on function public.kurcar_partida_cerrar(uuid, uuid, text) from public, anon, authenticated;
revoke execute on function public.kurcar_partida_a_medias(uuid) from public, anon, authenticated;
revoke execute on function public.kurcar_partida_crear(text) from public, anon;
revoke execute on function public.kurcar_partida_unirse(text, text) from public, anon;
revoke execute on function public.kurcar_partida_reclamar(uuid) from public, anon;
revoke execute on function public.kurcar_partida_botin(uuid, text) from public, anon;
revoke execute on function public.kurcar_partida_mano(uuid, text[]) from public, anon;
revoke execute on function public.kurcar_partida_atacar(uuid, text, text, text) from public, anon;
revoke execute on function public.kurcar_partida_defender(uuid, text) from public, anon;
revoke execute on function public.kurcar_partida_abandonar(uuid) from public, anon;
grant execute on function public.kurcar_partida_crear(text) to authenticated;
grant execute on function public.kurcar_partida_unirse(text, text) to authenticated;
grant execute on function public.kurcar_partida_reclamar(uuid) to authenticated;
grant execute on function public.kurcar_partida_botin(uuid, text) to authenticated;
grant execute on function public.kurcar_partida_mano(uuid, text[]) to authenticated;
grant execute on function public.kurcar_partida_atacar(uuid, text, text, text) to authenticated;
grant execute on function public.kurcar_partida_defender(uuid, text) to authenticated;
grant execute on function public.kurcar_partida_abandonar(uuid) to authenticated;
