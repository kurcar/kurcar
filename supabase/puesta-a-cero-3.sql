-- KURCAR: puesta a cero 3 (13-12-2026, petición de Pedro). Empezar el juego desde 0.
-- 1) BORRA la cuenta con apodo "Kur" (y todo lo suyo). Si no hay exactamente una cuenta con ese apodo,
--    no borra NADA y enseña la lista de cuentas (apodo y email) para comprobarlo.
-- 2) A TODOS los demás les borra cartas, progreso, nivel, puntos de la clasificación, ofertas del mercadillo,
--    partidas en línea, amigos y matrículas cazadas. Las cuentas, contraseñas, apodos, códigos de
--    recuperación y avisos del móvil se conservan.
-- Al volver a entrar, cada jugador empieza sin cartas y con el lote de bienvenida.
-- Se pega entero en Supabase → SQL Editor → Run. Todo o nada: si algo falla, no se cambia nada.
do $$
declare
  n int;
  kur uuid;
  lista text;
  t text;
begin
  select count(*), min(user_id::text)::uuid into n, kur from public.perfiles where lower(apodo) = 'kur';
  if n <> 1 then
    select string_agg(coalesce(p.apodo, '(sin apodo)') || ' — ' || coalesce(u.email, '?'), ' | ' order by u.email)
      into lista from auth.users u left join public.perfiles p on p.user_id = u.id;
    raise exception 'No he encontrado una sola cuenta con apodo "Kur" (encontradas: %). No se ha borrado nada. Cuentas: %', n, lista;
  end if;
  delete from auth.users where id = kur;   -- se lleva en cascada todo lo suyo

  foreach t in array array['ofertas','partidas','cartas','progreso','kurcar_niveles','kurcar_resultados',
                            'kurcar_amigos','kurcar_matriculas','kurcar_ia_uso'] loop
    if to_regclass('public.' || t) is not null then
      execute format('delete from public.%I', t);
    end if;
  end loop;
  raise notice 'Hecho: cuenta "Kur" cerrada y todo lo demás a cero.';
end $$;

-- Para comprobar: deben quedar 2 cuentas y 0 cartas.
select (select count(*) from auth.users) as cuentas, (select count(*) from public.cartas) as cartas;
