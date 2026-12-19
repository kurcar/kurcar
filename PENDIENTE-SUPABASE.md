# Pendiente de subir a Supabase

Lista de lo que Pedro tiene que pegar o subir en Supabase. Cuando esté hecho, se borra de aquí.
Proyecto: "kurcar" en https://supabase.com/dashboard.

**Cómo se pega un archivo SQL:** Supabase → SQL Editor → New query → pegar el archivo ENTERO → Run.
Todos se pueden volver a ejecutar sin romper nada.

Hecho el 19-12-2026: social.sql, recuperar.sql, matriculas.sql, avisos.sql, función kurcar-avisos (con "Verify JWT" apagado),
kurcar-ia actualizada (busca en Google) y contraseña mínima de 8. Catálogo pegado el 19-12-2026 (hasta el Fiat Tipo 1.4).

## Pendiente

Nada urgente. Lo que se repite:

1. **`supabase/catalogo.sql`** (se actualiza cada noche con los coches nuevos): para que los coches nuevos se puedan cambiar
   en el mercadillo y regalar. Pegar siempre la versión más reciente (los lunes se le recuerda a Pedro).
   Comprobar: `select exists(select 1 from public.kurcar_catalogo where clave = '<último coche añadido>');` → true.
