-- KURCAR: contador de usos de la IA (Gemini) por jugador y día.
-- Sirve para que nadie gaste él solo la cuota gratis de Google. Se puede ejecutar varias veces sin error.
create table if not exists public.kurcar_ia_uso (
  user_id uuid not null references auth.users(id) on delete cascade,
  dia date not null default (now() at time zone 'Europe/Madrid')::date,
  n int not null default 0,
  primary key (user_id, dia)
);
alter table public.kurcar_ia_uso enable row level security;
revoke all on public.kurcar_ia_uso from anon, authenticated;   -- solo la toca la función de abajo

-- Suma un uso al jugador conectado y dice si puede seguir. LÍMITE: 25 usos al día por jugador
-- (cambiar el número de abajo si hace falta). Devuelve los usos que le quedan hoy.
create or replace function public.kurcar_ia_contar()
returns int language plpgsql security definer set search_path = '' as $$
declare yo uuid := auth.uid(); hoy date := (now() at time zone 'Europe/Madrid')::date; usados int;
  limite constant int := 25;
begin
  if yo is null then raise exception 'sin_cuenta'; end if;
  insert into public.kurcar_ia_uso (user_id, dia, n) values (yo, hoy, 1)
    on conflict (user_id, dia) do update set n = public.kurcar_ia_uso.n + 1
    returning n into usados;
  if usados > limite then raise exception 'limite_diario'; end if;
  return limite - usados;
end $$;

revoke execute on function public.kurcar_ia_contar() from public, anon;
grant execute on function public.kurcar_ia_contar() to authenticated;
