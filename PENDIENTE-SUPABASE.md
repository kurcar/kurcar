# Pendiente de subir a Supabase

Lista de lo que Pedro tiene que pegar o subir en Supabase. Cuando esté hecho, se borra de aquí.
Proyecto: "kurcar" en https://supabase.com/dashboard.

**Cómo se pega un archivo SQL:** Supabase → SQL Editor → New query → pegar el archivo ENTERO → Run.
Todos se pueden volver a ejecutar sin romper nada.

Hecho el 19-12-2026: social.sql, recuperar.sql, matriculas.sql, avisos.sql, función kurcar-avisos (con "Verify JWT" apagado),
kurcar-ia actualizada (busca en Google) y contraseña mínima de 8. garajes.sql pegado el 20-12-2026. Catálogo pegado el 28-12-2026 (hasta el Audi A3 1.9 TDI). coronas.sql pegado el 28-12-2026.

## Pendiente

0. **`supabase/fotos.sql`** (01-01-2027, IMPORTANTE para que aguante con muchos jugadores; 2 minutos): pegarlo entero
   en el Editor SQL y darle a Run. Crea la "caja" de fotos de las cazas (Storage → bucket `cazas`) y sus reglas.
   Mientras no esté, el juego sigue igual que antes (foto dentro de la carta). Comprobar: `select * from kurcar_uso();`
   → sale una tabla con jugadores, tamaño de la base de datos y de las fotos.

1. **Entrar con Google** (opcional, aplazado por Pedro el 20-12-2026; 20-30 min con el Mac). Antes, decidir el email de contacto
   que verán los jugadores (recomendado: un Gmail solo para Kurcar, que sirve también para la política de privacidad): crear la "llave" en Google Cloud
   (OAuth, tipo "Aplicación web", URI de redirección `https://lmmrcdyxepmllcaefira.supabase.co/auth/v1/callback`),
   pegar su ID y su secreto en Supabase → Authentication → Sign In / Providers → Google, y añadir
   `https://kurcar.github.io/kurcar/` en Authentication → URL Configuration → Redirect URLs. Después avisar a Claude
   para poner `GOOGLE_LOGIN=true` en index.html (hasta entonces el botón no sale).

Lo que se repite:

2. **`supabase/catalogo.sql`** (se actualiza cada noche con los coches nuevos): para que los coches nuevos se puedan cambiar
   en el mercadillo y regalar. Pegar siempre la versión más reciente (los lunes se le recuerda a Pedro).
   Comprobar: `select exists(select 1 from public.kurcar_catalogo where clave = '<último coche añadido>');` → true.
