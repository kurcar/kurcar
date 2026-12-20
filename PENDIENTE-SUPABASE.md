# Pendiente de subir a Supabase

Lista de lo que Pedro tiene que pegar o subir en Supabase. Cuando esté hecho, se borra de aquí.
Proyecto: "kurcar" en https://supabase.com/dashboard.

**Cómo se pega un archivo SQL:** Supabase → SQL Editor → New query → pegar el archivo ENTERO → Run.
Todos se pueden volver a ejecutar sin romper nada.

Hecho el 19-12-2026: social.sql, recuperar.sql, matriculas.sql, avisos.sql, función kurcar-avisos (con "Verify JWT" apagado),
kurcar-ia actualizada (busca en Google) y contraseña mínima de 8. Catálogo pegado el 19-12-2026 (hasta el Fiat Tipo 1.4).

## Pendiente

1. **`supabase/garajes.sql`** (20-12-2026): ver el garaje de otro jugador desde la clasificación y el premio por invitar amigos.
   Sin él, la app dice "aún no está activado en el servidor" en esas dos cosas y lo demás sigue igual.
2. **Entrar con Google** (opcional, cuando haya un rato con el Mac; 20-30 min): crear la "llave" en Google Cloud
   (OAuth, tipo "Aplicación web", URI de redirección `https://lmmrcdyxepmllcaefira.supabase.co/auth/v1/callback`),
   pegar su ID y su secreto en Supabase → Authentication → Sign In / Providers → Google, y añadir
   `https://kurcar.github.io/kurcar/` en Authentication → URL Configuration → Redirect URLs. Después avisar a Claude
   para poner `GOOGLE_LOGIN=true` en index.html (hasta entonces el botón no sale).

Lo que se repite:

3. **`supabase/catalogo.sql`** (se actualiza cada noche con los coches nuevos): para que los coches nuevos se puedan cambiar
   en el mercadillo y regalar. Pegar siempre la versión más reciente (los lunes se le recuerda a Pedro).
   Comprobar: `select exists(select 1 from public.kurcar_catalogo where clave = '<último coche añadido>');` → true.
