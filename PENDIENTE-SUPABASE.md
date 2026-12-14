# Pendiente de subir a Supabase

Lista de lo que Pedro tiene que pegar o subir en Supabase. Cuando esté hecho, se borra de aquí.
Proyecto: "kurcar" en https://supabase.com/dashboard.

**Cómo se pega un archivo SQL:** Supabase → SQL Editor → New query → pegar el archivo ENTERO → Run.
Todos se pueden volver a ejecutar sin romper nada, salvo el de cerrar la cuenta Kur (paso 1), que la segunda vez solo dirá que ya no la encuentra.

## En este orden

1. **`supabase/cerrar-kur.sql`** (14-12-2026): cierra SOLO la cuenta con apodo "Kur". A los demás no les toca nada.
   Al final enseña las cuentas que quedan y cuántas cartas tiene cada una. Si sale un error con la lista de cuentas, no ha borrado nada: mándamelo.
2. **`supabase/catalogo.sql`** (se actualiza cada noche con los coches nuevos): para que los coches nuevos se puedan cambiar en el mercadillo y regalar. Pegar siempre la versión más reciente.
3. **`supabase/social.sql`** (14-12-2026): fase 3, la liga semanal, la actividad de amigos y los regalos.
4. **`supabase/recuperar.sql`** (13-12-2026): el código de recuperación de contraseña.
5. **`supabase/matriculas.sql`** (13-12-2026): para que un mismo coche no lo puedan cazar dos personas.
6. **`supabase/avisos.sql`** (13-12-2026, actualizado el 14-12 con el aviso de regalos): los avisos en el móvil.

## Funciones (Edge Functions)

Supabase → Edge Functions. Se crean o actualizan copiando el código del archivo. Te guío paso a paso cuando llegue el momento.

7. **Crear `kurcar-avisos`** con `supabase/functions/kurcar-avisos/index.ts` (avisos en el móvil; necesita el paso 6).
8. **Volver a desplegar `kurcar-ia`** con `supabase/functions/kurcar-ia/index.ts`, si no lo has hecho desde el 09-12-2026. Así la IA busca la ficha del coche en Google al cazar.

## Ajuste recomendado (no es un archivo)

9. Authentication → Policies (o Providers → Email): **contraseña mínima de 8 caracteres**.
