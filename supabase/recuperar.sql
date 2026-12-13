-- KURCAR: recuperar la contraseña con un CÓDIGO DE RECUPERACIÓN (13-12-2026).
-- El email gratis de Supabase no llega a gente de fuera del equipo, así que en vez de mandar un email,
-- cada jugador puede crear (con la sesión abierta) un código secreto y apuntárselo. Si olvida la
-- contraseña, con su email + ese código pone una contraseña nueva.
-- Se puede ejecutar varias veces sin error. Pegar en Supabase → SQL Editor → Run.

create extension if not exists pgcrypto with schema extensions;

-- Solo se guarda la huella cifrada del código (bcrypt), nunca el código.
create table if not exists public.kurcar_recuperacion (
  user_id uuid primary key references auth.users(id) on delete cascade,
  codigo_hash text not null,
  creado timestamptz not null default now()
);
alter table public.kurcar_recuperacion enable row level security;
revoke all on public.kurcar_recuperacion from anon, authenticated;

-- Intentos fallidos, para frenar a quien pruebe códigos a lo loco.
create table if not exists public.kurcar_recuperacion_intentos (
  email text not null,
  t timestamptz not null default now()
);
create index if not exists kurcar_recuperacion_intentos_email on public.kurcar_recuperacion_intentos (email, t);
alter table public.kurcar_recuperacion_intentos enable row level security;
revoke all on public.kurcar_recuperacion_intentos from anon, authenticated;

-- ¿Tengo código? (para avisar a quien aún no lo ha creado)
create or replace function public.kurcar_tengo_codigo()
returns boolean language sql stable security definer set search_path = '' as $$
  select exists (select 1 from public.kurcar_recuperacion where user_id = auth.uid())
$$;

-- Crear (o cambiar) el código. Devuelve el código UNA sola vez; el anterior deja de valer.
create or replace function public.kurcar_codigo_nuevo()
returns text language plpgsql volatile security definer set search_path = '' as $$
declare
  yo uuid := auth.uid();
  letras text := 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';   -- sin 0/O ni 1/I para no confundirse
  b bytea := extensions.gen_random_bytes(12);
  cod text := '';
begin
  if yo is null then raise exception 'sin_sesion'; end if;
  for i in 0..11 loop
    cod := cod || substr(letras, 1 + (get_byte(b, i) % length(letras)), 1);
    if i in (3, 7) then cod := cod || '-'; end if;
  end loop;
  insert into public.kurcar_recuperacion (user_id, codigo_hash, creado)
    values (yo, extensions.crypt(cod, extensions.gen_salt('bf', 8)), now())
    on conflict (user_id) do update set codigo_hash = excluded.codigo_hash, creado = now();
  return cod;
end $$;

-- Poner contraseña nueva con email + código. Lo puede llamar cualquiera (sin sesión), por eso:
--  * máximo 5 intentos fallidos por email cada hora y 200 en total cada hora;
--  * la misma respuesta (false) tanto si el email no existe como si el código está mal;
--  * el código solo vale una vez (después hay que crear otro);
--  * se cierran las sesiones abiertas de esa cuenta en otros móviles.
create or replace function public.kurcar_recuperar(email text, codigo text, nueva text)
returns boolean language plpgsql volatile security definer set search_path = '' as $$
declare
  e text := lower(trim(coalesce(kurcar_recuperar.email, '')));
  c text := upper(regexp_replace(coalesce(codigo, ''), '[^A-Za-z0-9]', '', 'g'));
  uid uuid; h text;
begin
  delete from public.kurcar_recuperacion_intentos where t < now() - interval '1 day';
  if (select count(*) from public.kurcar_recuperacion_intentos where kurcar_recuperacion_intentos.email = e and t > now() - interval '1 hour') >= 5
     or (select count(*) from public.kurcar_recuperacion_intentos where t > now() - interval '1 hour') >= 200 then
    raise exception 'demasiados_intentos';
  end if;
  if length(coalesce(nueva, '')) < 8 or nueva !~ '[A-Za-z]' or nueva !~ '[0-9]' then
    raise exception 'contrasena_floja';
  end if;
  select u.id, r.codigo_hash into uid, h
    from auth.users u join public.kurcar_recuperacion r on r.user_id = u.id
    where lower(u.email) = e;
  -- el código se guarda con guiones (XXXX-XXXX-XXXX): se comprueba con y sin ellos
  if uid is null or length(c) <> 12
     or extensions.crypt(substr(c,1,4) || '-' || substr(c,5,4) || '-' || substr(c,9,4), h) <> h then
    -- se devuelve false (no un error) para que el intento fallido quede apuntado
    insert into public.kurcar_recuperacion_intentos (email) values (e);
    return false;
  end if;
  update auth.users set encrypted_password = extensions.crypt(nueva, extensions.gen_salt('bf', 10)), updated_at = now()
    where id = uid;
  delete from public.kurcar_recuperacion where user_id = uid;
  begin
    delete from auth.refresh_tokens where user_id = uid::text;
    delete from auth.sessions where user_id = uid;
  exception when others then null;  -- si Supabase cambia esas tablas, la contraseña ya está cambiada igualmente
  end;
  delete from public.kurcar_recuperacion_intentos where kurcar_recuperacion_intentos.email = e;
  return true;
end $$;

revoke execute on function public.kurcar_tengo_codigo() from public, anon;
revoke execute on function public.kurcar_codigo_nuevo() from public, anon;
revoke execute on function public.kurcar_recuperar(text, text, text) from public;
grant execute on function public.kurcar_tengo_codigo() to authenticated;
grant execute on function public.kurcar_codigo_nuevo() to authenticated;
grant execute on function public.kurcar_recuperar(text, text, text) to anon, authenticated;
