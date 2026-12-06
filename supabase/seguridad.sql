-- KURCAR: refuerzos de seguridad (06-12-2026). Se puede ejecutar varias veces sin error.
-- Pegar entero en Supabase → Editor SQL → + Nuevo → Ejecutar.

-- ========== 1) BORRAR MI CUENTA ==========
-- Cada jugador puede borrar su cuenta y TODO lo suyo (cartas, progreso, apodo, ofertas, contador de IA):
-- todas esas tablas están enlazadas a auth.users con "on delete cascade".
create or replace function public.kurcar_borrar_cuenta()
returns void language plpgsql security definer set search_path = '' as $$
declare yo uuid := auth.uid();
begin
  if yo is null then raise exception 'sin_cuenta'; end if;
  delete from auth.users where id = yo;
end $$;

revoke execute on function public.kurcar_borrar_cuenta() from public, anon;
grant execute on function public.kurcar_borrar_cuenta() to authenticated;

-- ========== 2) LÍMITES DE TAMAÑO ==========
-- Para que nadie pueda llenar la base de datos (500 MB en el plan gratis) con datos enormes o millones de filas.
-- "not valid": no revisa lo que ya hay guardado, solo lo nuevo.
alter table public.cartas drop constraint if exists cartas_tamano;
alter table public.cartas add constraint cartas_tamano
  check (pg_column_size(datos) < 400000 and char_length(id) <= 64) not valid;   -- una carta con foto ocupa ~200 KB como mucho

alter table public.progreso drop constraint if exists progreso_tamano;
alter table public.progreso add constraint progreso_tamano
  check (pg_column_size(datos) < 300000) not valid;

-- Máximo de cartas por jugador
create or replace function public.kurcar_tope_cartas()
returns trigger language plpgsql security definer set search_path = '' as $$
begin
  if (select count(*) from public.cartas where user_id = new.user_id) >= 3000 then
    raise exception 'demasiadas_cartas';
  end if;
  return new;
end $$;
revoke execute on function public.kurcar_tope_cartas() from public, anon, authenticated;

drop trigger if exists kurcar_tope_cartas on public.cartas;
create trigger kurcar_tope_cartas before insert on public.cartas
  for each row execute function public.kurcar_tope_cartas();
