# Pendiente de subir a Supabase

Lista de lo que Pedro tiene que pegar o subir en Supabase. Cuando esté hecho, se borra de aquí.
Proyecto: "kurcar" en https://supabase.com/dashboard.

**Cómo se pega un archivo SQL:** Supabase → SQL Editor → New query → pegar el archivo ENTERO → Run.
Todos se pueden volver a ejecutar sin romper nada.

## En este orden

(Hechos el 19-12-2026: social.sql, recuperar.sql, matriculas.sql y avisos.sql.)

2. **`supabase/catalogo.sql`** (se actualiza cada noche con los coches nuevos): para que los coches nuevos se puedan cambiar en el mercadillo y regalar. Pegar siempre la versión más reciente.

## Funciones (Edge Functions)

Supabase → Edge Functions. Se crean o actualizan copiando el código del archivo. Te guío paso a paso cuando llegue el momento.

7. ✅ `kurcar-avisos` creada (19-12-2026). Falta comprobar que en Settings está APAGADO "Verify JWT with legacy secret" (la función comprueba la cuenta ella misma).
8. **Volver a desplegar `kurcar-ia`** con `supabase/functions/kurcar-ia/index.ts`, si no lo has hecho desde el 09-12-2026. Así la IA busca la ficha del coche en Google al cazar.

## Ajuste recomendado (no es un archivo)

9. Authentication → Policies (o Providers → Email): **contraseña mínima de 8 caracteres**.
