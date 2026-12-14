-- KURCAR: cerrar SOLO la cuenta con apodo "Kur" (petición de Pedro, 14-12-2026).
-- Borra esa cuenta y todo lo suyo (cartas, progreso, ofertas, partidas, amigos, nivel...).
-- A los DEMÁS jugadores no les toca NADA: conservan sus cartas y su progreso.
-- Si no hay exactamente una cuenta con ese apodo, no borra NADA y enseña la lista de cuentas (apodo y email).
-- Se pega entero en Supabase → SQL Editor → Run. Todo o nada: si algo falla, no se cambia nada.
do $$
declare
  n int;
  kur uuid;
  lista text;
begin
  select count(*), min(user_id::text)::uuid into n, kur from public.perfiles where lower(apodo) = 'kur';
  if n <> 1 then
    select string_agg(coalesce(p.apodo, '(sin apodo)') || ' — ' || coalesce(u.email, '?'), ' | ' order by u.email)
      into lista from auth.users u left join public.perfiles p on p.user_id = u.id;
    raise exception 'No he encontrado una sola cuenta con apodo "Kur" (encontradas: %). No se ha borrado nada. Cuentas: %', n, lista;
  end if;
  delete from auth.users where id = kur;   -- se lleva en cascada todo lo suyo
  raise notice 'Hecho: cuenta "Kur" cerrada. Las demás siguen igual.';
end $$;

-- Para comprobar: cuentas que quedan (con su apodo) y cuántas cartas tiene cada una.
select coalesce(p.apodo, '(sin apodo)') as apodo, (select count(*) from public.cartas c where c.user_id = u.id) as cartas
from auth.users u left join public.perfiles p on p.user_id = u.id order by 1;
