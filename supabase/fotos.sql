-- Kurcar: fotos de las cazas en el almacén de archivos de Supabase (01-01-2027).
-- Para que aguante con muchos jugadores: las fotos ya no van dentro de la carta (llenaban la base de datos, 500 MB gratis),
-- sino en el almacén de archivos (Storage, 1 GB gratis aparte). Se puede ejecutar varias veces sin error.
-- Después de enlinea.sql (vuelve a escribir kurcar_partida_mover para que la foto viaje en las partidas a extremo).

-- 1) La "caja" de las fotos: privada, solo JPG/PNG/WEBP y como mucho 600 KB por foto.
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('cazas', 'cazas', false, 600000, array['image/jpeg','image/png','image/webp'])
on conflict (id) do update set public = false, file_size_limit = 600000,
  allowed_mime_types = array['image/jpeg','image/png','image/webp'];

-- 2) Reglas: cada jugador escribe y borra SOLO en su carpeta (la de su id). Ver: cualquiera con cuenta
--    (hace falta para copiar la foto de una carta ganada a extremo). Sin cuenta, nadie ve nada.
drop policy if exists "kurcar cazas ver" on storage.objects;
drop policy if exists "kurcar cazas subir" on storage.objects;
drop policy if exists "kurcar cazas cambiar" on storage.objects;
drop policy if exists "kurcar cazas borrar" on storage.objects;
create policy "kurcar cazas ver" on storage.objects for select to authenticated
  using (bucket_id = 'cazas');
create policy "kurcar cazas subir" on storage.objects for insert to authenticated
  with check (bucket_id = 'cazas' and (storage.foldername(name))[1] = (select auth.uid()::text));
create policy "kurcar cazas cambiar" on storage.objects for update to authenticated
  using (bucket_id = 'cazas' and (storage.foldername(name))[1] = (select auth.uid()::text))
  with check (bucket_id = 'cazas' and (storage.foldername(name))[1] = (select auth.uid()::text));
create policy "kurcar cazas borrar" on storage.objects for delete to authenticated
  using (bucket_id = 'cazas' and (storage.foldername(name))[1] = (select auth.uid()::text));

-- 3) Partidas a extremo: la carta cazada que pasa al ganador lleva también el nombre de su foto (fn);
--    el móvil del ganador la copia a su carpeta.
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
              then jsonb_build_object('foto', d->'foto') else '{}'::jsonb end
      || case when (d->>'fn') ~ '^[0-9a-f-]{36}/[A-Za-z0-9_-]{1,64}\.jpg$'
              then jsonb_build_object('fn', d->'fn') else '{}'::jsonb end);
  exception when others then return null;
  end;
  delete from public.cartas where user_id = de and id = carta_id;
  return c || jsonb_build_object('id', nid);
end $$;
revoke execute on function public.kurcar_partida_mover(uuid, uuid, text) from public, anon, authenticated;

-- 4) Medidor de uso: para saber cuándo hay que dar el siguiente paso. Se mira en el Editor SQL con:
--      select * from kurcar_uso();
--    Solo lo puede usar el dueño del proyecto (desde el panel de Supabase), no los jugadores.
create or replace function public.kurcar_uso()
returns table (que text, valor text, limite_gratis text)
language sql security definer set search_path = '' as $$
  select 'Jugadores con cuenta', (select count(*) from auth.users)::text, '50.000 al mes'
  union all select 'Jugadores activos (últimos 7 días)',
    (select count(distinct user_id) from public.progreso where actualizado > now() - interval '7 days')::text, '—'
  union all select 'Cartas guardadas', (select count(*) from public.cartas)::text, '—'
  union all select 'Cartas con la foto aún dentro', (select count(*) from public.cartas where datos ? 'foto')::text, 'irán bajando solas'
  union all select 'Base de datos', pg_size_pretty(pg_database_size(current_database())), '500 MB'
  union all select 'Fotos de cazas (almacén)',
    pg_size_pretty(coalesce((select sum((metadata->>'size')::bigint) from storage.objects where bucket_id = 'cazas'), 0)),
    '1 GB'
  union all select 'Número de fotos de cazas', (select count(*) from storage.objects where bucket_id = 'cazas')::text, '—'
$$;
revoke execute on function public.kurcar_uso() from public, anon, authenticated;
