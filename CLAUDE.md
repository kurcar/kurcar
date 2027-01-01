# Kurcar

Juego de cartas coleccionables de coches (tipo Top Trumps) en español. El dueño es Pedro: no es programador, explícale las cosas claras y sin jerga, y ve paso a paso.

## Origen
La app nació como un artifact de claude.ai (un solo `index.html` + carpeta `photos/`). Se ha traído a Claude Code para hacerla crecer.

## Estructura actual
- `index.html` — toda la app (HTML + CSS + JS en un único archivo, ~450 KB).
- `photos/` — fotos reales de coches (Wikimedia Commons), una por modelo.

## Publicación
- Repositorio público: https://github.com/kurcar/kurcar (cuenta de GitHub `kurcar`).
- Web (GitHub Pages, rama `main`, raíz): https://kurcar.github.io/kurcar/ — se actualiza sola 1-2 min después de cada `git push`.
- Los commits se firman con el email privado de GitHub (`...@users.noreply.github.com`), nunca con el Gmail de Pedro: todo lo que se sube es público.
- La herramienta `gh` está en `~/.local/bin/gh` (el Homebrew del Mac está roto; no usarlo).

## IMPORTANTE: funciones que solo existían dentro de claude.ai
El artifact usaba el "runtime" de claude.ai, que FUERA de claude.ai no existe. Hay que sustituirlo:

| Lo que usaba | Para qué | Dónde (aprox.) | Sustituto propuesto |
|---|---|---|---|
| `user.id()` | Identificar al jugador | — | ✅ HECHO: login con email y contraseña de Supabase (botón "Entrar" en la cabecera) |
| `db.collection("data/users/...")` | Guardar colección de cada jugador | — | ✅ HECHO: `Almacen` = navegador sin cuenta, Supabase con cuenta (ver abajo) |
| `db.collection("matriculas")` | Registro de matrículas ya fotografiadas | buscar `registry()` | ✅ HECHO: `matriculaReservar()` + `supabase/matriculas.sql` (ver abajo) |
| `db.collection("intercambios")` | Cambios de cartas repetidas entre jugadores | — | ✅ HECHO: mercadillo con Supabase (ver abajo) |
| `sample.json(...)` | IA: reverso de carta, tasación por foto, motor de juego, tapar matrícula | buscar `obtenerIA` | ✅ HECHO: Gemini (gratis) vía función de Supabase `kurcar-ia` (ver abajo) |

## Guardado de la colección (`Almacen`) y Supabase
Todo el guardado de cartas y progreso pasa por la variable `Almacen` en `index.html` (buscar "Almacen"). Cada almacén tiene 4 funciones: `cargar()`, `guardarCarta(c)`, `borrarCarta(id)`, `guardarMeta(m)`.
- **Sin cuenta**: `AlmacenNavegador` → IndexedDB (si falla, localStorage). La primera vez copió lo que hubiera en localStorage (`cdc-cards`, `cdc-meta`).
- **Con cuenta**: `AlmacenSupabase` → tablas `cartas` (user_id, id, datos jsonb) y `progreso` (user_id, datos jsonb). Esquema y reglas de seguridad (RLS) en `supabase/esquema.sql`.
- **Al entrar**: `cargarDeLaNube()` sube a la cuenta las cartas que hubiera en el navegador y las quita de él (solo las ya subidas). Los sobres diarios ya reclamados en la nube no se duplican (`juntarMeta`).
- **Al entrar/salir** la página se recarga; `initStore()` mira si hay sesión y elige el almacén.
- Si la nube falla al cargar, se juega en el navegador (botón "Sin conexión") y se sube la próxima vez.
- Proyecto Supabase: `lmmrcdyxepmllcaefira` (nombre "kurcar"). En el código solo van la URL y la clave **publicable** (`sb_publishable_...`), que son públicas a propósito. NUNCA la clave secret/service_role ni la contraseña de la base de datos.
- Ajustes hechos en Supabase: "Confirm email" APAGADO (el email gratis de Supabase no llega a gente de fuera del equipo); Site URL = https://kurcar.github.io/kurcar/.
- Librería: `@supabase/supabase-js@2.118.0` en `vendor/` (antes jsDelivr). Si no carga, el botón de cuenta se oculta y se juega sin cuenta.
- `uid` = id del jugador en Supabase cuando ha entrado. `db` (de claude.ai) sigue en `null`.

## Seguridad y app instalable — 06-12-2026
- `vendor/supabase-js-2.118.0.js`: la librería de Supabase va dentro del repo (sacada de npm, que comprueba su huella), ya no se carga de jsDelivr. Al actualizarla: `npm pack @supabase/supabase-js@X`, copiar `package/dist/umd/supabase.js` a `vendor/` con la versión en el nombre y cambiar el `<script>` y la lista de `sw.js`.
- `<head>` de `index.html`: política de seguridad (CSP) que solo deja conectar con Supabase y cargar fuentes de Google. Si se añade otra web (una API, imágenes de fuera…), hay que añadirla ahí o el navegador la bloqueará.
- Contraseñas: para CREAR cuenta, 8 caracteres con letras y algún número, y sin el nombre del email; para ENTRAR, 6 (cuentas antiguas). Recomendado en Supabase: Authentication → Providers/Policies → mínimo 8.
- Borrar mi cuenta: botón en el diálogo de cuenta → `kurcar_borrar_cuenta()` (`supabase/seguridad.sql`, borra el usuario y todo lo suyo en cascada). El mismo SQL limita el tamaño de cartas (400 KB) y progreso (300 KB) y el número de cartas (3000 por jugador).
- No hay recuperación de contraseña por email (el email gratis de Supabase no llega a gente de fuera; haría falta un servidor de correo propio, SMTP). En su lugar, **código de recuperación** (13-12-2026): `supabase/recuperar.sql`. Al entrar se ofrece crear un código XXXX-XXXX-XXXX (`codigoOfrecer`, diálogo `#cod-dlg`; "Ahora no" = 3 días); se guarda solo su huella (bcrypt). En la portada, "He olvidado mi contraseña" (estado `recuperar`) → `kurcar_recuperar(email,codigo,nueva)` (5 fallos/hora por email). También en el diálogo de cuenta ("Código de recuperación").
- Política de privacidad: `privacidad.html` (enlazada en la portada, el alta y la cuenta). FALTA poner un email de contacto de Kurcar (buscar "PENDIENTE"); nunca el Gmail de Pedro sin preguntarle.
- App instalable (PWA): `manifest.webmanifest`, `sw.js` (página: red primero; fotos/iconos/vendor: guardados; nunca toca Supabase), iconos en `iconos/` (generados con la fuente Saira Stencil One). Aviso "Instala Kurcar" (`#instalar`) en iPhone (Compartir → Añadir a pantalla de inicio) y Android (botón Instalar); si se cierra no vuelve (`kurcar-instalar-no`). Si cambia algo de `sw.js`, subir `VERSION`.

## Portada (pantalla de entrada) — 05-12-2026
- `#portada` en `index.html` (CSS `.po-*`, objeto `Portada`). Estados: `cargando` → `inicio` (Crear cuenta / Ya tengo cuenta) → `form`; `sinred` si no carga Supabase (botón "Jugar sin conexión").
- Hace falta cuenta para jugar: sin sesión, `initStore()` se para en la portada. Con sesión, la portada se desvanece al cargar la colección.
- `hacerCuenta()` es el alta/entrada común a la portada y al diálogo de cuenta de la cabecera.

## Sobres y recompensas — 05-12-2026 (diseño de Pedro)
- `SOBRES` en `index.html`: básico (`normal`, 2 gratis/día), bronce (cada reto diario), plata (ganar a la máquina, máx. 3/día: `premioBatalla`), oro (retos semanales y medallas; `mejorado` = alias antiguo), leyenda (medallas m3, m9, m12) y bienvenida (10: 1 legendaria, 1 épica, 1 rara, 7 comunes).
- Sobres por riesgo (07-12-2026, opción 2 de Pedro): 7 niveles, de peor a mejor: básico, bronce, plata, oro, leyenda, **diamante** (mín. épica) y **campeón** (0 % comunes, mín. legendaria).
  - Ganar a la máquina (`PREMIO_MAQUINA`, máx. 3/día): amistoso → bronce, a muerte → plata, extremo → oro.
  - Ganar en línea a una persona (`PREMIO_ENLINEA`, `premioEnLinea()`, máx. 3/día en `meta.olp`, una vez por partida y solo si se jugaron 2 duelos o más): amistoso → plata, a muerte → oro, extremo → diamante.
  - Retos difíciles semanales (`hardTasks()`, sobre diamante): 3 victorias a muerte/extremo (`meta.sem.arr`), 2 victorias en línea (`meta.sem.ol`), cazar 5 días distintos. Hazaña (`hazana()`, sobre campeón): los 6 retos de la semana.
- Cada carta sortea su rareza con las `odds` del tipo; `min` garantiza una rara/épica. Lo gordo es difícil en los corrientes (básico: ~1 % de sobres con legendaria).
- Retos semanales (`weeklyTasks`, semana desde el lunes, `meta.sem`): cazar 10, ganar 5 batallas, abrir 8 sobres. Contador diario de batallas en `meta.bat`. En Retos hay una tabla "¿Qué puede salir en cada sobre?".
- En batallas "a muerte"/"extremo" se ganan además las cartas del rival (como antes).
- Sobres de promoción (06-12-2026): `SOBRES.promo` con coches fijos (`coches:[...]`) y `PROMOS` + `grantPromos()`: cada jugador CON CUENTA recibe una vez cada promo (marca `meta.claimed["promo:<id>"]`). Primera: "promo-405-ronda" (Peugeot 405 GL y Seat Ronda 1.6, petición de Pedro). Segunda (07-12-2026): "promo-categorias" (`SOBRES.categorias`, 4 cartas: una legendaria, una épica, una rara y una común, al azar). Para otra promo: añadir sus coches al catálogo con foto e historia y una entrada nueva en `PROMOS` con otro id (y su `kind` en `SOBRES` si trae otros coches).
- Máquina "lista" (06-12-2026, objeto `CPU` en `index.html`, sin IA de internet): no ve las cartas escondidas; recuerda las enseñadas, guarda sus buenas cartas, defiende con la justa y sacrifica cuando un duelo está perdido. Comentarios 🤖 bajo el resultado del duelo.
  - Bajada de dificultad (07-12-2026, Pedro: que la gente se pique entre ellos, no contra la máquina): la máquina elige sus 5 DESPUÉS que el jugador (`manoMaquina()`), al azar entre coches de la misma media que la mano del jugador en esa batalla (antes: sus 5 mejores cartas), y se equivoca a propósito un 30 % de las jugadas (`CPU.FALLO`). Ya no usa `CPU.mano`. Simulación por batalla contra un jugador sencillo: antes la máquina ganaba ~55-85 %; ahora el jugador gana ~50 %, la máquina ~35 % y el resto empates. Para ajustar: subir/bajar `CPU.FALLO`.

## Puesta a cero (empezar de cero) — 05-12-2026
- OJO: antes se llamaba "temporada"; ahora es `const PUESTA_CERO=2` (se guarda en `meta.temporada`, nombre antiguo). NO es lo mismo que las temporadas del álbum (abajo).
- `const PUESTA_CERO=3` en `index.html` (3 = 13-12-2026: todos desde 0 en el móvil. El SQL de puesta a cero total en Supabase se descartó el 14-12-2026: Pedro solo quiere cerrar la cuenta "Kur" con `supabase/cerrar-kur.sql`, sin tocar a los demás). Si el progreso de un jugador (`meta.temporada`) es de una temporada anterior, `borrarTemporadaVieja()` borra sus cartas (navegador y nube) y le da el sobre de bienvenida (`kind:"bienvenida"`, 10 cromos, el primero épico o legendario).
- Las cartas de regalo (`STARTER`) ya NO están en la colección de nadie; siguen en el catálogo de sobres y en las barajas rivales.
- `supabase/temporada2.sql` borra cartas, progreso y ofertas de todos (se ejecutó/ejecuta a mano). Para otra puesta a cero: subir TEMPORADA y, si se quiere, un SQL igual.

## IA con Gemini (cazar coches) — decidido por Pedro el 05-12-2026: gratis con Google
- `obtenerIA(fondo)` en `index.html`: dentro de claude.ai usa la IA de Claude; fuera, `iaGemini` (hace falta cuenta). Las tareas automáticas (`fondo=true`: retasar y re-tapar matrículas de cartas antiguas) NO usan Gemini, para no gastar usos.
- `iaGemini.json(prompt,{images})` imita a `sample.json`: añade `IA_NOTA` (formato JSON, cajas en 0-1) y `cajasIA()` pasa cajas en escala 0-1000/`box_2d` a fracciones.
- Función de Supabase: `supabase/functions/kurcar-ia/index.ts` (Deno). Comprueba la cuenta y el límite diario (`kurcar_ia_contar`, `supabase/ia.sql`, 25 usos/día/jugador), y prueba modelos en orden (`GEMINI_MODELOS`, por defecto gemini-flash-latest → 2.5-flash → flash-lite) si uno no existe o se queda sin cuota.
- Secretos en Supabase (Edge Functions → Secrets): `GEMINI_API_KEY` (clave gratis de Google AI Studio, de Pedro). NUNCA en el repo.
- Cuentas de IA por jugador y día: `CAZAS_DIA=10` fotos de caza + `HISTORIAS_DIA=15` historias del reverso = 25, igual que el límite de Supabase (`meta.caz` = {d, n cazas, h historias}; contador "X de 10 fotos" en la barra de hoy). Si la IA no llega a contestar, no cuenta.
- Los sobres NO gastan IA (sus cartas ya están en el código). Las historias del reverso de los coches del catálogo van escritas en `REV`: todo coche que salga en sobres debe tener su historia en `REV`, así darle la vuelta no gasta IA.
- Si Google está saturado (503 "google"), `iaGemini` reintenta 2 veces (4 s y 8 s).
- Cazas pendientes (08-12-2026, idea de Pedro: que nunca se pierda una caza): si la IA no contesta, la foto (1800 px, `fotoPendiente`) se guarda EN ESE MÓVIL (`Pendientes`: IndexedDB "kurcar-pendientes", si falla localStorage) y `reintentarPendientes()` la convierte en carta sola (al abrir, cada 5 min y al volver a la app; botón "Intentar ahora" en `#pend`). Gasta foto del día al reintentar; si no quedan, espera a mañana. La lógica de caza está en `cazarImagen(img,zona,t)` + `terminarCaza(res)`; la carta guarda la hora de la foto original.
- Cajas de la IA (09-12-2026): Gemini a veces da la caja de la matrícula en píxeles, en 0-100 o como esquinas; `cajaReal()` prueba esas lecturas y `cajaSensata()` descarta cajas enormes (antes se "borraba" toda la foto: carta con foto lisa beige y caza lentísima). Si no hay caja sensata, se pregunta a Gemini solo por la matrícula (1 uso más).
- Caza en dos partes (09-12-2026, para que la carta salga antes): la foto pide solo datos y frase; la historia del reverso se pide después en segundo plano (`historiaDeFondo(c)` → `genBack`, gasta 1 de las 15 historias del día). Si no quedan o falla, se escribe al darle la vuelta. El estado de la caza dice cuántos segundos ha tardado Google (`iaUltimoTiempo`).
- Más acierto (09-12-2026, opciones 2 y 3 de Pedro): (2) la caza manda 2 imágenes: la foto entera a 1024 px y un recorte ampliado del centro a 1600 px (`recorteDetalle`) para leer emblemas; las cajas se refieren a la 1.ª. (3) Para cartas cazadas, la petición de la historia (`genBack0`, `buscar:true`) pide también a Gemini que BUSQUE en Google la ficha de esa versión (`FICHA_TXT`); `fichaBuena()` solo cambia los números si se parecen (±40-60 %) y marca `fv:1` + `fuente` ("Ficha comprobada en internet" en el análisis). La función `kurcar-ia` acepta `buscar` (herramienta `google_search`, sin formato JSON forzado); si la búsqueda falla o se agota, repite sin buscar. HAY QUE REDESPLEGAR la función en Supabase para que busque (si no, todo sigue igual, sin búsqueda).
- Placa KURCAR (10-12-2026, petición de Pedro): `hidePlate()` borra la matrícula (`inpaintPlate`) y encima dibuja una placa "KURCAR" como la de la portada (`placaKurcar()`: blanca, franja azul con estrellas y E, letras negras), del tamaño e inclinación de la matrícula y oscurecida según la luz de alrededor. Si `refinePlate` encuentra la placa blanca, `esquinasPlaca()` saca sus 4 esquinas (más la franja azul) y `pegarEnCuadri()` la pega con perspectiva, sin difuminar nada; el color se ajusta al blanco de la placa real (`blancoPlaca`). Si no (placas amarillas, noche cerrada), rectángulo con la caja de Gemini sobre el difuminado. Las cartas antiguas siguen con el difuminado.
- Placa mejor cuadrada (16-12-2026, Pedro: en dos Mercedes salía torcida y sin sentido): `hidePlate(cv,box,esq)` prueba 3 formas y cada una pasa por `cuadValido` (arriba/abajo casi paralelos, lados casi verticales, 2-7 veces más ancha que alta, cerca de la caja de Google): 1) zona blanca de la placa con bordes ajustados por rectas (`esquinasPlaca` + `rectaRobusta`; antes 4 píxeles sueltos, un bulto torcía la placa); 2) por las LETRAS (`placaPorLetras`: fila de 4-10 manchas oscuras iguales; sirve con coche blanco y placa sin marco; la franja azul da el alto); 3) las 4 esquinas que ahora da Google (`placa_esquinas` → `esqFrac`). Si nada cuadra, placa con proporción de placa dentro de la caja (no del tamaño de la caja). `hidePlate.metodo` dice cuál se usó. Pruebas: `placa.js` + fotos y placas sintéticas (`sint.py`) en `placas/` del scratchpad. Las cartas ya cazadas no cambian: volver a cazar el mismo coche le cambia la foto.
- Plan gratis de Google: límite de peticiones al día, y Google puede usar lo que se envía para mejorar sus productos.
- Prueba sin internet de la función: con Deno, simulando `fetch` (ver historial de la sesión).

## Mercadillo de cromos (intercambios)
- SQL en `supabase/intercambios.sql` (se puede re-ejecutar sin error). Tablas `perfiles` (apodo único, visible para jugadores con cuenta) y `ofertas`.
- Las operaciones las hace la base de datos (funciones `security definer`): `kurcar_publicar`, `kurcar_aceptar`, `kurcar_retirar`. La interna `kurcar_nueva_carta` no la puede llamar nadie desde fuera.
- Al aceptar, Supabase mueve las dos cartas de una vez: el autor recibe la suya aunque no esté conectado. Al abrir Kurcar, `mkAvisos()` le enseña "¡X ha aceptado tu oferta!".
- Solo se cambian repetidas de sobre (`tradables()` en el cliente; el servidor comprueba que sea tuya, de sobre y no cazada). Máximo 5 ofertas abiertas.
- Las cartas que llegan por cambio llevan `cambio:true` y un id nuevo (`x...`).
- Se necesita cuenta y apodo. El email nunca se muestra; solo el apodo.
- Probado con las cuentas `prueba-kurcar@example.com` / `prueba2-kurcar@example.com` (contraseña de prueba en los scripts del scratchpad, no en el repo).
- Seguridad (05-12-2026): las cartas que llegan de internet NO son de fiar (cada jugador puede escribir lo que quiera en sus cartas de la nube). En el cliente, `limpiaCarta()` limpia las cartas de la nube y del mercadillo, y `picOf()` solo acepta fotos de `photos/` o `data:image` (`fotoSegura`). En Supabase, `kurcar_limpia()` deja solo los datos normales de la carta al publicar/aceptar. Al pintar HTML, usar siempre `esc()` con datos de cartas.
- Catálogo oficial (05-12-2026): en el mercadillo solo se cambian cartas del catálogo (STARTER + PRIZES + CATALOG), y Supabase pone siempre sus datos oficiales (`kurcar_oficial()`, tabla `kurcar_catalogo`). En el cliente, `OFICIALES` filtra `tradables()`.
  - **Al añadir coches nuevos al juego**: ejecutar `node herramientas/generar-catalogo.js` y pegar `supabase/catalogo.sql` en Supabase. Si no, los coches nuevos no se podrán cambiar (no se rompe nada más).
  - Orden si se monta desde cero: `esquema.sql` → `catalogo.sql` → `intercambios.sql` → `enlinea.sql` → `clasificacion.sql` → `social.sql` → `recuperar.sql` → `matriculas.sql` → `avisos.sql` → `garajes.sql` → `coronas.sql` → `fotos.sql`.
- Límite conocido: el juego confía en el cliente para los sobres. Un tramposo puede darse copias de cartas REALES (con datos oficiales) y cambiarlas, pero ya no puede inventarse cartas ni trucar sus datos. Arreglarlo del todo = abrir los sobres en el servidor (cambio grande, pedir OK a Pedro).
- Pruebas: en este Mac, Chrome headless sirve, pero para esperar a la nube usar tiempo real (la página envía el informe por POST a un servidor local), no `--virtual-time-budget`.

Mientras no se sustituyan, esas partes no funcionarán al abrir la app en local.

## Jugar en línea (06-12-2026)
- SQL: `supabase/enlinea.sql` (re-ejecutable; antes `intercambios.sql` por los apodos). Tablas `partidas` (pública para los 2 jugadores: estado, marcador, reto, `historial` de duelos destapados) y `partida_secretos` (mano y carta de ataque; cada uno ve solo la suya).
- Todo lo decide Supabase: `kurcar_partida_crear` (código de 4 letras, hace falta apodo), `_unirse`, `_mano` (5 cartas de `cartas` del jugador; catálogo = datos oficiales, cazadas = limpias y con números topados por `kurcar_partida_carta`), `_atacar`, `_defender` (destapa y apunta), `_abandonar` (gana el otro). Partidas de más de 2 días se borran al crear otra.
- Cliente: objeto `OL` en `index.html` (recuadro `#online`/`#ol-box` en Batalla; reutiliza la pantalla `#game` con `M.online`). Pregunta cada 2 s (6 s con la app en segundo plano). Sin categoría. Desde el 07-12-2026 sí da sobres de premio y XP (ver Sobres y Niveles).
- Apuestas (petición de Pedro, 06-12-2026, aceptando el riesgo de que alguien se haga dos cuentas): quien crea elige Amistoso / A muerte / Extremo (`partidas.apuesta`); el que se une tiene que aceptarlo (`kurcar_partida_unirse(cod, acepto)`, si no da el error `apuesta:<modo>`). Al terminar, `kurcar_partida_cerrar` reparte: extremo = todas las cartas que eligió el perdedor (`partida_secretos.usadas`) pasan al ganador; a muerte = estado `botin` y el ganador elige una (`kurcar_partida_botin`). Las mueve `kurcar_partida_mover` (id nuevo `w...`, datos oficiales o limpios, la foto solo si es `data:image`). Abandonar = perder (también las cartas). Si al rival le toca y lleva 3 min sin jugar, sale "reclamar la victoria" (`kurcar_partida_reclamar`). No se puede empezar otra partida con una a medias (`tienes_partida`).
- Límite conocido: el perdedor podría borrar sus cartas a mitad de partida para no darlas (solo se pasan las que siguen en su garaje).
- Prueba de punta a punta: Postgres local + dos navegadores (`enlinea.js` en el scratchpad de la sesión).

## Niveles y clasificación (07-12-2026)
- SQL: `supabase/clasificacion.sql` (re-ejecutable; después de `enlinea.sql`).
  - `kurcar_resultados`: lo rellena un trigger (`kurcar_resultado`) cuando una partida en línea recibe `fin`. Solo con rival y 2+ duelos. Puntos: ganar amistosa 3, a muerte 4, extremo 5, empate 1; contra el mismo rival solo cuentan 3 partidas/día.
  - `kurcar_niveles` + `kurcar_guardar_xp(xp)`: la XP solo sube, máx. 3000/día. `kurcar_nivel_de(xp)` = misma fórmula que el cliente.
  - `kurcar_amigos` + `kurcar_amigo_anadir/quitar(apodo)` (no hace falta que el otro acepte).
  - `kurcar_clasificacion(vista)`: 'general' | 'semana' | 'amigos'; top 50 + tu puesto; orden puntos → nivel → XP.
- Cliente (`index.html`): `XP` (cuánto da cada cosa), `nivelDe()`, `ganarXP()`, `premioNivel()` (subir: bronce; cada 5 oro; cada 10 diamante; cada 25 campeón), `meta.xp`, `meta.nivelPremio`. La primera vez la XP se calcula con cazas y retos ya hechos, sin premios atrasados. Barra de nivel en Retos (`#nivel`), número en el botón de cuenta (`#nv-b`), aviso `#nv-aviso`. Clasificación en Batalla (`#clasif`, objeto `CL`).
- Límite conocido: la XP la cuenta el móvil (se puede trucar hasta 3000/día); los PUNTOS de la clasificación los cuenta Supabase y no se pueden trucar salvo jugando contra una cuenta propia (frenado a 3 partidas/día por rival).
- OJO carreras: cuando haya km/€ de carreras, decidir si dan XP y repasar los premios por nivel (son sobres gratis).

## Álbum de cromos (10-12-2026, idea de Pedro)
- Pestaña "Álbum" (`#album`, `pintarAlbum()`), al lado de Batalla. Solo cromos de SOBRE (los cazados no entran).
- El álbum se monta solo con `PACKPOOL` (`albumLista()`): cada coche nuevo con foto que entre en sobres aparece solo en su página. Numeración seguida por año.
- Páginas (`ALB_SECC` + `albSeccion()`): Los de todos los días, SUV y todoterrenos, Eléctricos e híbridos, Deportivos, Años 90-2000, Años 70-80, Clásicos (<1970), Leyendas (legendarias).
- Pegar: botón "¡Pégalo!" o "Pegar los N que tengo" (`albPegar`): se apunta en `meta.album` y se queda pegado PARA SIEMPRE. DECISIÓN de Pedro (13-12-2026, antes se bloqueaban): la carta pegada se sigue pudiendo usar, cambiar y apostar (ya no se usa `pegada`).
- Premios (`ALB_PREMIO`/`ALB_PAGINA`, marca `meta.claimed["alb:<pagina>"]`): página completa = sobre plata; Clásicos = oro; Leyendas = diamante; álbum entero = campeón (`alb:todo`). OJO economía de carreras: son sobres gratis.
- Aviso rojo en la pestaña (`#alb-b`) con los que se pueden pegar.

## Dificultad de sobres y álbum (12-12-2026, Pedro: "es muy fácil, tiene que costar más")
- Cromos por sobre (`SOBRES[k].cartas`): básico, bronce y plata 3; oro y leyenda 4; diamante y campeón 5 (antes todos 5). Un sobre puede llevar su propio número (`pack.cartas`, lo usa `rollPack(kind,tier,pack)`).
- Retos de hoy: los difíciles (`dif:1` en `POOL` y "Caza 3 coches") dan bronce de 3 cromos; los fáciles, de 2 (`cromosReto`). Etiqueta "DIFÍCIL" en Retos.
- Ganar a la máquina: máx. 2 sobres/día (`SOBRES_BATALLA_DIA`, antes 3).
- Coches que aún no tienes: `ALB_NUEVO=1` (antes salían 6 veces más que uno sin repetir); los repetidos siguen bajando.
- Simulación (jugador muy activo, todos los retos): antes ~46 cromos/día, páginas en 4-10 días y álbum en ~35 días; ahora ~24 cromos/día, páginas en 2-3 semanas y álbum (Leyendas) en ~2,5 meses. Para ajustar: `cartas` de `SOBRES`, `ALB_NUEVO`, `SOBRES_BATALLA_DIA`, `ALB_PAGINA`.

## Cambios del 13-12-2026 (lista de Pedro)
- Un coche, un cazador: `supabase/matriculas.sql` (tabla `kurcar_matriculas` con la huella `h` de la matrícula, nunca la matrícula; `kurcar_matricula_reservar(huella)` → 'tuya'/'otro', máx. 40 nuevas/día). Al ejecutarlo apunta los coches ya cazados (el primero se lo queda). En `cazarImagen`, antes de tapar la matrícula. Si el SQL no está o falla, la caza sigue (no bloquea).
- Etiquetas: el número grande de la carta es la MEDIA (pone "media" debajo); mito 1 = "Histórico" (antes "Clásico", se confundía con la época). La sección de Retos es "Tus cazados".
- Quitado el modo "Dos jugadores en este móvil" (el código `M.pvp` sigue).
- Compartir cromo: botón "Compartir" en la carta ampliada → `imagenCarta(c)` dibuja una imagen 1080x1350 y `compartirCarta` abre el menú de compartir del móvil (o descarga + WhatsApp con texto).
- Ubicación (opcional): casilla "Apuntar dónde cazo cada coche" en Cazar (`kurcar-geo`). `lugarActual()` pide la posición, la redondea y pregunta el barrio/pueblo a OpenStreetMap Nominatim (en la CSP). Se guarda SOLO el nombre (`c.lugar`), y en Madrid pone sola la zona (`ZONAS`). No viaja en partidas en línea ni mercadillo.
- Avisos en el móvil (push): `supabase/avisos.sql` + función `supabase/functions/kurcar-avisos/index.ts` (cifrado Web Push hecho a mano con WebCrypto, probado; crea sola sus llaves VAPID en `kurcar_push_claves`; usa `SUPABASE_SERVICE_ROLE_KEY`, que Supabase pone solo). Cliente: objeto `Avisos` (diálogo de cuenta → "Avisos en el móvil", y botón en la espera de partida en línea). Tras cada jugada en línea / aceptar un cambio, `Avisos.avisar(tipo,id)`; la base de datos decide a quién avisar (`kurcar_aviso_preparar`) y no repite. Mientras alguien mira la partida (`Avisos.activo()` cada 25 s → `kurcar_push_activo`), no se le avisa. `sw.js` (VERSION kurcar-v2) enseña el aviso. En iPhone solo con Kurcar instalado (iOS 16.4+). Idea pendiente: aviso diario de sobres gratis (necesita tareas programadas en Supabase).
- Para que funcione todo esto, Pedro tiene que pegar en Supabase: `recuperar.sql`, `matriculas.sql`, `avisos.sql`, y crear la función `kurcar-avisos`.

## Economía progresiva y batallas por categorías (14-12-2026, Pedro: "como el FIFA Ultimate"; sustituye lo anterior donde choque)
- Probabilidades de `SOBRES`: básico 92/7,5/0,5/0 (comunes/raras/épicas/legendarias), bronce 88/11/1/0, plata 78/19/2,8/0,2, oro 65/28/6,5/0,5, leyenda 50/35/14/1, diamante 35/40/23/2, campeón 15/40/40/5. Nuevo `legendario` (1 cromo, legendario seguro): álbum completo sin Leyendas (`alb:casi`) y niveles 25, 50, 75…
- Retos de hoy y de la semana dan 1 cromo + XP (`sobrePorReto`/`cromosReto`/`xpReto`): fácil → 1 cromo con suerte de básico (+20 XP), difícil → de bronce (+40), semanal → de plata (+80). Medallas, retos difíciles semanales y hazaña siguen dando sobre.
- Subir de nivel (`premioNivel`): básico; cada 5 plata; cada 10 oro; cada 25 legendario.
- Batallas contra la máquina: `CATS` con dificultad `st` (★/★★) y nivel mínimo `nv` (nivel 1: comunes, utilitarios, media ≤65, <20.000 €; luego compactos, países, SUV, marca del día (`marcaDia`), clásicos…, deportivos y raras (8), mitos y lujo (12), épicas+legendarias (15), solo legendarias (25)). Cada día `catsDelDia()` elige 3 para tu nivel (una ★★ si hay) + Libre siempre. Premio (`premioMaquina`, máx. 2/día): amistoso libre 1 cromo / ★ básico / ★★ bronce; a muerte bronce/plata/oro; extremo plata/oro/diamante. XP de batalla ×1,5 (★) o ×2 (★★).
- En línea contra personas: sigue sin categoría y con `PREMIO_ENLINEA` (pendiente: categorías también ahí, necesita Supabase).
- Simulación (`sim2.js` del scratchpad): jugador muy activo (2 victorias/día, todos los retos y la hazaña semanal) ~19 cromos/día, nivel 10 en 10 días, 25 en ~2 meses; todo menos Leyendas en ~7 semanas; Leyendas ~1,5 años; ~3 legendarios/mes. Jugador normal (sin retos difíciles semanales): ~11 cromos/día, páginas con épicas tardan más de un año, ~0,1 legendarios/mes. Mandos: `odds` de `SOBRES`, `PREMIO_MAQUINA`, `premioNivel`, `XP`, `ALB_NUEVO`.
- OJO carreras: cuando se compren sobres con km/€, ajustar precios a esta economía.
- 2.ª versión (14-12-2026, Pedro: "no puede costar un año tener cartas buenas"): SIN sobres gratis diarios (`DAILY_PACKS=0`). Lote de bienvenida al abrir cuenta (`SOBRES_INICIO`): sobre de bienvenida de 12 (1 épica, 2 raras, 9 comunes; ya sin legendaria) + 2 de plata. Retos de hoy: 2 cromos cada uno (fácil con suerte de básico, difícil de bronce) y completar los 3 (`t:<fecha>`) = sobre de plata. Cada día: "Caza 2 coches" + un reto de batalla (r15/r16) + otro al azar. Plata 72/22/5,8/0,2 y oro 55/32/12,5/0,5. Niveles: bronce; cada 5 oro; cada 10 diamante; cada 25 legendario. Simulación (`sim3.js`): jugador normal (retos + 2 batallas fáciles) ~16 cromos/día, nivel 10 en 11 días, 25 en ~2 meses, páginas comunes en ~2 semanas, páginas con épicas en 3-4 meses, todo menos Leyendas en ~5 meses, ~1 legendario cada 3 meses; muy activo: todo menos Leyendas en ~5 semanas.

## Más difícil, álbum por tipos y carta más fácil de manejar (16-12-2026, Pedro: "70 cromos en dos días")
- Economía (sustituye lo anterior donde choque): subir de nivel = 1 cromo (`premioNivel`→"normal" + `cromosNivel`, texto `premioNivelTxt`); cada 5 bronce; cada 10 oro; cada 25 legendario. Retos de hoy: 1 cromo cada uno (`cromosReto`); los 3 juntos (`t:`) = 2 cromos con suerte de plata. Medallas: bronce (las difíciles m3/m9/m12 siguen leyenda). Abrir sobres ya no da XP (`XP.sobre=0`). Pase: un escalón cada 400 XP (`PASE_XP`). Máquina: 1 premio al día (`SOBRES_BATALLA_DIA=1`); amistoso libre 1 cromo, ★ 2, ★★ sobre básico. En línea: 2 premios/día. Reto semanal "Abre 5 sobres" (antes 8).
- Simulación (`sim6.js` del scratchpad, 3 cazas + los 3 retos + 1 victoria al día): ~36 cromos de regalo al empezar (bienvenida, promos, medallas) y luego ~9-10 al día (antes ~23). Páginas Compactos/Berlinas/Familiares ~2,5 semanas, SUV ~2,5 meses, Deportivos y Clásicos ~5-6 meses, todo menos Leyendas ~7 meses; nivel 16 al mes; ~0,7 legendarias/mes.
- Álbum: páginas por TIPO de coche (`albSeccion`): Compactos y utilitarios, Berlinas, Monovolúmenes y furgonetas, SUV, Todoterrenos y pickups, Eléctricos, Deportivos y GTI (deportivo/roadster o compacto/berlina no común con GTI/Cupra/RS/Turbo… o ≥150 CV, `ALB_GTI`), Clásicos (antes de 1980, cualquier tipo) y Leyendas (legendarias, cualquier tipo). Los híbridos van con su carrocería. Marcas de premio nuevas `alb:<id>`.
- Carta abierta (`#sheet`): arriba solo "‹ Volver" y la lupa; abajo, fijos, ‹ / "Dar la vuelta" / ›. Tocar la carta = darle la vuelta (también en la ampliada; tocar fuera = cerrar). El botón "atrás" del móvil cierra la ampliada y luego la carta (`histPon`/`histQuita`, `popstate`).

## Menos texto: ayuda tras ⓘ (27-12-2026, Pedro: "hay que leer demasiado")
- Las explicaciones largas ya no están a la vista: botón ⓘ (`.ib`, `data-ayuda="<id>"`) que abre una hoja desde abajo (`#info-dlg`, `ayuda(id)`, textos en `AYUDA`). Ids: album, batalla, retos, modo, cat, nivel, pase, suerte, racha. Tocar fuera o "Entendido" cierra.
- La primera vez que se entra en Álbum, Batalla o Retos sale sola su ayuda (`ayudaPrimera`, marca `kurcar-ayuda-<pestaña>` en localStorage).
- Batalla: "Cómo se juega" plegado (`details.rulesbox`); modo con frase corta (`STAKE_TXT`; la larga en `STAKE_LARGO`); categoría solo "Si ganas: …" (detalle en `catAyuda`). Álbum: sin párrafo `alb-nota` (fecha de fin y coches que esperan en `albAyuda`). Retos: nivel, pase y suerte sin texto debajo.
- Al añadir una explicación nueva: mejor en `AYUDA` con su ⓘ que un párrafo a la vista.

## Rey del barrio y solo fotos del momento (27-12-2026, ideas de CarDex aprobadas por Pedro)
- SQL: `supabase/coronas.sql` (re-ejecutable; después de `esquema.sql` e `intercambios.sql`). HAY QUE PEGARLO EN SUPABASE. Tabla `kurcar_coronas` (semana, zona, jugador: su mejor coche). `kurcar_corona_apuntar(carta)` lee la carta de la nube (tuya, cazada con `h`, de esta semana, hora de Madrid) y la apunta; puntos = rareza×10000 + CV; empate: el primero. Si eres rey nuevo, lo apunta en `kurcar_actividad` (tipo `corona`). `kurcar_coronas_ver()`: reyes de la semana por zona, los tuyos y las zonas que ganaste la semana pasada.
- Zona = `c.zona` (distrito de Madrid); si es "Fuera de Madrid" y hay `lugar`, el pueblo (`kurcar_zona_de`).
- Cliente: objeto `CR`, `coronaApuntar(c)` (2,5 s después de cazar; aviso «👑 ¡Rey de X!»), `crCargar`/`crPintar`/`crLobby`, cuadro `#coronas` en Cazar (sigue a la zona elegida), lista en la hoja de ayuda (`AYUDA.coronas`). Premio: rey de alguna zona la semana pasada = 1 sobre de bronce (marca `corona:<lunes>`). OJO economía de carreras: sobre gratis.
- Límite conocido: la rareza la pone la IA en el móvil y la zona la elige el jugador; se puede trucar como la XP.
- Solo fotos del momento: `fotoDeAhora(file)` rechaza la foto si el archivo (`lastModified`) o la hora de la cámara (EXIF, `exifFecha`) tiene más de `FOTO_MAX_MIN=10` minutos. No gasta foto del día. Las cazas pendientes no pasan por aquí.

## Rediseño visual HECHO (fases 1-6, 28-12-2026, Pedro: "parece hecho por IA rápido")
- Problema visto: todo son cajas iguales con títulos en mayúsculas, amarillo en todas partes, sin protagonista por pantalla, cartas pequeñas (Garaje = lista tipo Excel), emojis mezclados con iconos, todo plano.
- Elegido: MEZCLA. Base estilo A "Garaje de noche" (oscuro con brillo azulado arriba, títulos Barlow Condensed cursiva 900 en mayúsculas, amarillo #ffb400 SOLO en el botón principal de cada pantalla, barra de abajo flotante con la cámara redonda en el centro, iconos de línea propios sin emojis, retos con anillo de progreso, racha/pase/suerte en 3 cuadritos) + de estilo B "Cromo clásico" las CARTAS (cromo con marco de color por rareza, media en chapa redonda, nombre debajo, un poco torcidas), los SOBRES (papel con rayas rojas y amarillas y borde de sierra) y el ÁLBUM entero en papel (cabecera azul con franjas amarilla y roja, títulos Alfa Slab One, huecos numerados).
- Cada pantalla con protagonista: Garaje = "La joya de tu garaje" (mejor carta en grande) + cuadrícula de cromos; Retos = sobres grandes arriba con botón Abrir; Batalla = tus 5 cartas en abanico contra la máquina + JUGAR grande + 3 recuadros (En línea, Liga, Rey).
- Maqueta: `herramientas/maqueta-diseno/` (`python3 m.py` → A y B; `python3 m2.py` → la mezcla; `node shot.js`/`shot2.js` sacan la imagen; necesita un enlace `photos` a la carpeta de fotos).
- Fase 1 HECHA (28-12-2026): bloque CSS "Rediseño fase 1" al final del primer `<style>` grande (antes de `<header>`): colores siempre oscuros (`html:root:not(#z)`), cabecera sin cinta, logo Barlow Condensed cursiva, barra de abajo flotante con cámara grande, cajas redondeadas (`--r:16px`) sin bordes blancos, botones redondeados, elegido = blanco. La portada sigue con su estilo.
- Fase 2 HECHA (28-12-2026): Garaje con título grande (`h2.tit`), subtítulo `#g-sub`, "La joya de tu garaje" (`pintarJoya()`, `#joya`, la de más media de lo que se ve) y vista de cuadrícula por defecto (`kurcar-vmode`). `.mini` es ahora un cromo en TODAS partes (marco papel/azul/morado/dorado por rareza, media en chapa amarilla, bandera arriba a la derecha, un poco torcido). Fuentes nuevas: Bungee y Alfa Slab One. `#gstats` sigue oculto.
- Fase 3 HECHA (28-12-2026): Retos con título, sobre de papel grande arriba (`.sb-hero`, rayas rojas con el color del tipo en el centro, borde de sierra; botón Abrir = el primero; los demás en `.sb-otros`), 3 cuadritos racha/pase/suerte (`#rt-tiles`, abren su ayuda), retos con anillo de progreso (`--v` desde la barra `.p`). La caja de racha y la de suerte antiguas siguen en el HTML pero ocultas.
- Fase 4 HECHA (28-12-2026): Batalla con título, arena (`#bt-arena`, `pintarArena()`: tus 5 de más media en abanico contra la carta "?" de la máquina; solo de adorno), botón JUGAR grande (`.bt-go`), 3 cuadritos En línea/Liga/Ranking (`.bt-tiles`, `data-ir` baja a su recuadro) y "Cómo se juega" debajo. En los cromos con lupa la bandera se aparta (`.mini:has(.lens)`).
- Fase 5 HECHA (28-12-2026): Cazar con título y subtítulo de fotos que quedan (`#cz-sub`), 3 cuadritos (cazados hoy, racha, retos) en `#today-bar`, coche del día y Rey del barrio con iconos de línea (sin emojis), visor de cámara grande con botón amarillo, zona en una tarjeta.
- Fase 6 HECHA (28-12-2026): Álbum dentro de un "libro" de papel (`.alb-libro`): tapa azul con franjas amarilla y roja, título "Álbum" Alfa Slab One, contador en Bungee; páginas `.alb-papel`, pestañas blancas con borde negro (elegida azul), huecos numerados, "¡Pégalo!" en rojo. Portada (28-12-2026): Pedro eligió la opción A "Garaje de noche" (`#portada.po-A`, sin cintas, logo KUR blanco + CAR amarillo, iconos de línea en vez de emojis, botones redondeados). Aviso flotante `#nv-aviso` a juego. REDISEÑO TERMINADO.
- Plan por fases, enseñando capturas a Pedro en cada una: 1) común (cabecera, barra flotante, iconos, colores); 2) Garaje; 3) Retos y sobres; 4) Batalla; 5) Cazar; 6) Álbum. Solo cambia cómo se ve, no cómo funciona.

## Aguantar muchos jugadores (01-01-2027, Pedro: "que nunca lleguemos a una cifra y no se pueda hacer nada")
- Fotos de las cazas FUERA de la base de datos: `supabase/fotos.sql` (re-ejecutable; después de `enlinea.sql`; HAY QUE PEGARLO EN SUPABASE). Bucket privado `cazas` (máx. 600 KB, jpg/png/webp): cada jugador escribe/borra solo en su carpeta `<uid>/`; ver: cualquiera con cuenta (para copiar la foto de una carta ganada a extremo). `kurcar_partida_mover` lleva también `fn`.
- Cliente (`index.html`, buscar "fotos de las cazas en el almacén"): `AlmacenSupabase.guardarCarta` sube la foto (`subirFotoCaza`) y en la nube la carta guarda solo `fn` = "<uid>/<id>.jpg"; en memoria la carta sigue con `foto`. `cargar()` pone las fotos de la copia del móvil (`FotosCache`, IndexedDB "kurcar-fotos") y `fotosDeFondo` baja las que faltan, copia a tu carpeta las de otro jugador y pasa al almacén 30 fotos antiguas por sesión (las que iban dentro de la carta). `limpiarFotosSueltas` (1/día) borra fotos de cartas que ya no tienes (>30 días). `borrarMisFotos` al borrar la cuenta. Si el bucket no existe o falla, `fotoNubeOff` y todo sigue como antes (foto dentro). `limpiaCarta` acepta `fn` solo con `fnSeguro`.
- Medidor: `select * from kurcar_uso();` en el Editor SQL (solo el dueño): jugadores, activos 7 días, cartas, cartas con foto aún dentro, tamaño de la base de datos (límite gratis 500 MB) y de las fotos (1 GB).
- Cuentas aproximadas (plan gratis): sin fotos, una carta ocupa ~1-2 KB → la base de datos aguanta cientos de miles de cartas. Fotos ~150 KB → 1 GB ≈ 6.500 cazas. Tráfico gratis 5 GB/mes (cada móvil baja cada foto una sola vez).
- Siguientes pasos cuando el medidor se acerque a los límites (ninguno obliga a rehacer la app): 1) plan Pro de Supabase (25 $/mes: 8 GB de base de datos, 100 GB de fotos, 250 GB de tráfico); 2) fotos más pequeñas para las cartas (p. ej. 800 px); 3) el barrio de la caza se pide a OpenStreetMap Nominatim (máx. 1 petición/s para toda la app): con muchos jugadores, calcular el distrito de Madrid en el móvil o usar otro servicio; 4) la IA (Gemini gratis) tiene límite diario por proyecto: con muchos jugadores, plan de pago de Google.

## Temporadas del álbum y pase de temporada (13-12-2026, idea de Pedro)
- Cada temporada dura 45 días (`TEMP_INICIO="2026-12-13"`, `TEMP_DIAS`). Temporada 1: 13-12-2026 → 26-01-2027; la 2 empieza el 27-01-2027. `TEMP_HOY`, `tempFin(t)`, `tempQuedan()`.
- Temporada 1 = los 181 coches con foto el 13-12-2026 (congelados en `herramientas/temporada1.txt`, no tocar). Cada coche nuevo, o viejo que consiga foto, va a la temporada SIGUIENTE: se apunta en `TEMP_COCHE` ("Marca Modelo": N). `node herramientas/temporadas.js` dice qué N poner y avisa si alguno se cuela ("SIN TEMPORADA").
- `PACKPOOL_TODO` = todos los coches con foto; `PACKPOOL` = solo los de temporadas ya empezadas (sobres, álbum, rivales, mercadillo). Desde la temporada 2, 7 de cada 10 cromos son de la temporada nueva (`TEMP_NUEVOS`).
- Álbum por temporada (`albumLista(t)`, selector de temporadas en la pestaña, numerado desde 1 en cada una). Los de antes se pueden seguir pegando siempre. Premios: temporada 1 con las marcas de siempre (`alb:<pagina>`), las demás `alb<t>:<pagina>` (`albClave`). Nadie pierde cartas.
- Pase de temporada (gratis): 40 escalones, uno cada 250 XP ganados en la temporada (`PASE_ESC`, `PASE_XP`, `meta.pase={t,base,hecho}`); un jugador normal sube ~1 al día. Premios (`pasePremio`): 1 cromo; cada 5 bronce; cada 10 plata; el 40 sobre legendario. Cuadro `#pase` en Retos. Se reinicia cada temporada (el nivel no).
- La tarea de cada noche añade 3 coches/noche (unos 135 por temporada) y los apunta en la temporada siguiente.
- OJO carreras/tienda: se podrán vender sobres de temporadas antiguas a otro precio.

## "Que enganche", fase 1 (14-12-2026, estudio de juegos adictivos pedido por Pedro)
- Estudio en el chat: premio incierto, suspense, sonido/luz, colección a medias, racha, tiempo limitado, lo social. Líneas que NO cruzar (acordado): nada de sobres con dinero real, no trucar el "casi", no castigar por no entrar, pocos avisos, probabilidades siempre visibles.
- Sonido: objeto `Sonido` + `SONIDOS` (todo con Web Audio, sin archivos). `Sonido.play(nombre,dato)`: rasgar, suspense({T,ms}), carta(rareza), paso(i), girar, duelo(w), victoria, derrota, empate, caza, pegar, premio, nivel, racha, clic (todos los botones). Botón altavoz `#son-b` en la cabecera (`kurcar-sonido`="no" = silencio). Muestra para escuchar: `muestra-sonidos.wav` (no se sube; se genera con `sonido.js` del scratchpad).
- Walkout (`walkout(c,fin)`): épicas y legendarias se destapan por partes (bandera y país, marca, año) con tambor antes de la carta; tocar = saltar.
- Racha de días JUGANDO (`rachaJuego`, `marcarDia`, `meta.dias`): cuenta si cazas, recoges un reto de hoy o terminas una batalla. Premios (`RACHA_PREMIOS`): 3 bronce, 7 plata, 14 oro, 30 diamante (y cada 30 más). Comodines (`meta.comodin={n,dias}`, máx. 2, empiezas con 1; +1 a los 7 y cada 30): `rachaComodin()` al abrir salva solo los días sueltos. La racha de CAZAR (`streak`) sigue para las medallas m11/m12.
- Contador de suerte (`SUERTE_MAX=600`, `meta.suerte`): cada cromo de sobre con probabilidades suma 1 (los de cartas fijas y el "elige 1 de 5" no); al llegar, legendaria segura; cualquier legendaria lo pone a 0. Barra `.suerte` en Retos.
- Simulación `sim4.js` (con racha, pase y suerte): normal ~17 cromos/día, ~1,6 legendarias/mes (antes 0,3), álbum sin Leyendas ~4 meses, Leyendas ~3 años; muy activo ~20/día, ~3,9 legendarias/mes.
- Arreglo (14-12-2026): `metaCompleta()` guardaba solo una lista fija de datos y se perdían al recargar la racha, los comodines, la suerte y el pase. Ahora guarda todo lo que haya en `meta` (`{...m, ...}`).

## "Que enganche", fase 2 (14-12-2026)
- Coche del día (`cocheDia()`, `MARCAS_CALLE`, sin repetir el de ayer): cazar uno de esa marca da doble XP (`esMarcaDia`, en `terminarCaza`). Cuadro `#cazadia` en Cazar.
- Evento de fin de semana (`EVENTOS`, `finde()`, `eventoDe(sábado)`: rota cada semana entre alemanes, japoneses, años 70-80, franceses, SUV, americanos, años 90). Sábado y domingo, 3 retos (`findeRetos`: cazar 3, ganar 2 batallas —`findeGana()` en `premioBatalla`/`premioEnLinea`, `meta.fin`—, jugar los 2 días); cada uno da `SOBRES.evento` (3 cromos, suerte de plata, mín. rara) con `pack.tema` → `rollPack` solo saca coches del tema (si no hay de esa rareza, de cualquiera). Clave `e:<sábado>:<id>`, +60 XP (`XP.retoFinde`). Cuadro `#finde` en Retos con cuenta atrás; entre semana anuncia el próximo.
- "Te falta poco" (`casiLista()`, cuadro `#casi` arriba en Retos): racha que se acaba hoy, evento que acaba hoy, 1 reto de hoy para el sobre de plata, página del álbum a ≤3 cromos (o que ya se puede completar pegando), pase/nivel cerca, suerte ≤30. Aviso flotante (`casiAviso`) como mucho 1 al día (`kurcar-casi`), solo con lo importante.
- Economía (`sim5.js`): jugador normal 17,2 → 18,1 cromos/día; álbum sin Leyendas ~4 semanas antes.
- Pendiente: los mismos avisos en el móvil (push) cuando la app está cerrada ("tu racha se acaba hoy"): necesita que Supabase mande avisos a una hora fija (pg_cron + pg_net llamando a `kurcar-avisos`). Antes, Pedro tiene que instalar `avisos.sql` y la función.

## "Que enganche", fase 3 (14-12-2026): liga, amigos y regalos
- SQL: `supabase/social.sql` (re-ejecutable; después de `clasificacion.sql`). HAY QUE PEGARLO EN SUPABASE; sin él, la app dice "aún no está activada en el servidor" y lo demás sigue igual.
- Amigos de verdad = los dos se han añadido (`kurcar_son_amigos`). `kurcar_amigos_lista()` da los tuyos y quién te ha añadido (botón "Añadir").
- Actividad (`kurcar_actividad`, 15 días): la app apunta con `actApuntar(tipo,dato)` cazas, épicas/legendarias de sobre, páginas del álbum, niveles y premios de racha (máx. 40/día, datos limpiados: solo marca, modelo, rareza; nunca el lugar). La base de datos apunta sola las victorias en línea (trigger en `kurcar_resultados`) y los ascensos de liga. Solo la ven los amigos de verdad (`kurcar_actividad_amigos`).
- Regalos (`kurcar_regalar(apodo,carta_id)`): 1 al día (índice único `de,dia`), solo a amigos de verdad, solo repetidos de sobre del catálogo (te queda otro), datos oficiales. Al abrir, `soAvisos()` → `kurcar_regalos_nuevos()` enseña "¡X te ha regalado un cromo!". Aviso push tipo `regalo` (añadido a `avisos.sql` y a la función `kurcar-avisos`: hay que volver a pegar/desplegar ambos).
- Liga semanal (`kurcar_liga`, `kurcar_liga_hist`): divisiones Bronce, Plata, Oro, Diamante, Leyenda; grupos de hasta 20 por la XP ganada en la semana (trigger en `kurcar_niveles`; la primera sincronización no cuenta). El primero que entra la semana siguiente cierra el grupo (`kurcar_liga_cerrar`): sube el 30 % de arriba con ≥500 XP, baja el 30 % de abajo (grupos de 4+) y quien no llegue a 100 XP. Premio en el cliente (`ligaPremio`, `LIGA_PREMIO`, marca `liga:<semana>`, con ≥500 XP): 1.º plata/oro/oro/diamante/diamante según división, 2.º-3.º bronce/plata/plata/oro/oro.
- Cliente: objeto `SO`, `soCargar`/`soPintar`/`soLobby` (cuadros `#liga` y `#social` en Batalla), `ligaResultados()`.
- Límite conocido: la XP la cuenta el móvil (máx. 3000/día), así que la liga se puede inflar hasta ese tope.
- Probado en Postgres local (`social-test.sql` del scratchpad) y en el navegador con Supabase simulado (`social.js`).

## Ideas de WAiNK: portada, garajes, invitar y Google (20-12-2026)
- Estudio en el chat de "WAiNK In Public" (web de un fan de GTA 6, 15-12-2026: escanear coches reales, garaje con valor, clasificación). Pedro pidió todo menos el contador en vivo (opción B, aparcada).
- Portada: tres frases cortas (`.po-tres`) en vez de `.po-sub`.
- SQL: `supabase/garajes.sql` (re-ejecutable; después de `clasificacion.sql` y `matriculas.sql`). HAY QUE PEGARLO EN SUPABASE.
- Garaje de otro (`kurcar_garaje(apodo)`): tocar un nombre en la clasificación abre `#gar-dlg` (`garAbrir`, `garHTML`): nivel, racha (calculada en Supabase con `dias` + `comodin.dias` del progreso), cazados, cromos, coches distintos, pegados en el álbum y sus 6 mejores por media. Supabase manda los coches con datos oficiales o limpios (`kurcar_oficial`/`kurcar_limpia`): NUNCA fotos de la calle ni lugar.
- Invitar (`kurcar_invitaciones`, `kurcar_invitado_por`, `kurcar_invitaciones_ver`, `kurcar_invitaciones_cobrar`): enlace `…/kurcar/?inv=APODO` (se guarda en `localStorage` `kurcar-inv` y se quita de la dirección; aviso `#po-inv` en la portada). La cuenta nueva (≤2 días) se apunta y recibe 1 sobre de bronce (`meta.claimed["inv:nuevo"]`). Quien invita cobra 1 bronce por invitado con 3 matrículas reservadas y 3 cartas cazadas, máx. 5 al mes (marca `inv:<id>`). Cuadro `#invitar` en Batalla (`invPintar`, `invLobby`, `invCompartir`). OJO economía de carreras: son sobres gratis.
- Límite conocido: con "Confirm email" apagado se pueden hacer cuentas falsas; el freno es tener que cazar 3 coches (matrícula + IA) y el máximo de 5 al mes.
- Entrar con Google: `GOOGLE_LOGIN=false` (botón `#po-google`, `entrarGoogle`). Para encenderlo, Pedro tiene que configurar Google Cloud + Supabase (pasos en `PENDIENTE-SUPABASE.md`). A quien entra con Google no se le ofrece código de recuperación (`cuenta.google`).
- Política de privacidad actualizada (garaje visible, invitaciones, Google).
- Prueba: Postgres local (`/tmp/kt`) + `gar.js` del scratchpad (navegador con Supabase simulado).

## Derechos de autor (21-12-2026)
- Pedro quería patentar la app: se le explicó que en España/Europa no se patentan programas ni reglas de juego; lo útil es registrar la marca "Kurcar" en la OEPM (o EUIPO) y consultar a un agente de la propiedad industrial. Pendiente de que él lo haga.
- `LICENSE`: "© 2026 Kurcar. Todos los derechos reservados" (no se puede copiar ni reutilizar), con excepciones: fotos de Wikimedia (su licencia), supabase-js (MIT), fuentes de Google (OFL). Aviso también en la portada, el diálogo de cuenta y `privacidad.html`. No poner el nombre de Pedro sin preguntarle.

## Fotos de coches (06-12-2026)
- 128 coches con foto (los que salen en sobres = `PACKPOOL`, solo los que tienen foto). Quedan ~50 del catálogo sin foto (no salen en sobres).
- Herramienta: `herramientas/fotos-wikimedia.py` (busca candidatas, se miran a ojo, baja la elegida a 960x640 con autor y licencia). Wikimedia frena si se va rápido: `PAUSA=4`.
- Desde ~20-12-2026 Wikimedia frena mucho (error 429 y "Search is currently too busy"): la herramienta espera y repite sola (24-12-2026), pero cada coche puede tardar 10-30 min. Usar `PAUSA=10`-`15`, sin límite de tiempo corto, y no lanzar dos a la vez. Si el autor sale vacío, elegir otra foto.
- OJO: si GitHub Pages se lanza segundos después de un push, a veces publica el commit anterior (pasó el 27-12-2026). Comprobar con `gh api repos/kurcar/kurcar/actions/runs` que el `head_sha` es el último.
- Créditos: la lista del Garaje solo enseña los coches que tienes; el autor de cada foto sale al ampliar la carta (`creditoFoto`).

## Ideas y deseos de Pedro (hoja de ruta)
- **Futuro modo carreras → dinero (07-12-2026):** los km hechos en carreras se cambiarán por dinero del juego (1 km = 1 €) y con ese dinero se comprarán sobres. AVISAR a Pedro si algún cambio puede afectar a esto (economía de sobres, precios, km de `MODO_CARRERAS`). Idea: añadir `precio` a cada tipo de `SOBRES` y una tienda; el dinero tendría que guardarlo/validarlo Supabase para que no se pueda trampear.
- **Para más adelante (07-12-2026, le gustan a Pedro):** clasificación general y clasificación de amigos, y niveles de jugador (subir de nivel con experiencia). Otras ideas de juego propuestas, sin decidir: duelo a ciegas, batalla con presupuesto, draft, mundial de marcas, torre/escalera, ¿más o menos?, reto del día, liga entre amigos. Clasificación, niveles y dinero deberían contarse en Supabase (no en el móvil) para que no se puedan trucar.
- **Pendiente de pensar (08-12-2026):** cuando la IA no acierta la versión exacta de un coche cazado (ej.: Golf GTI MK4 25 Aniversario 180 CV salió como GTI 150 CV, foto trasera de noche). Corregir a mano permite trampas (poner la versión potente). Idea a proponer: "corregir con foto de prueba": el jugador hace una 2.ª foto del detalle que lo demuestra (emblema, llantas, interior) y la IA confirma o no; los números siempre los pone la IA. Pedro le dará una vuelta.
- **Pendiente (09-12-2026): caza lenta.** Aun en dos partes, Google (plan gratis) tarda mucho en la caza y en la historia. Buscar solución cuando haya algo nuevo (otro modelo/servicio más rápido, plan de pago…).
- **Idea de Pedro (09-12-2026): sacar el modelo exacto por la matrícula** (como Oscaro o la DGT). Oscaro/DGT no tienen API pública y copiar sus webs incumple sus condiciones. Opciones de pago encontradas: openapi.com "Spanish Car Check" (~0,40 € + IVA por consulta), Zylalabs y RegCheck (precio a consultar). La matrícula es dato personal: avisar en la política de privacidad. Pendiente de que Pedro decida si quiere pagar.
- **Idea aparcada (10-12-2026): mejorar la foto de caza.** A) revisar en el móvil si la foto sale movida/oscura/cortada antes de mandarla (sin gastar IA); B) cámara propia con marco y disparo automático (en iPhone no se controla enfoque ni flash). Pedro prefiere dejarlo como está de momento; si se retoma, empezar por la A.
- **Ideas para la media, aparcadas (13-12-2026, Pedro: "de momento lo dejamos así"):** recomendadas: (1) desafíos de plantilla tipo SBC del FIFA (entregar repetidos con media mínima a cambio de sobres) y (3) premio "David contra Goliat" (ganar con mano de menos media = premio/XP extra). Otras: valor del equipo (media de tus 5 mejores) en perfil/clasificación/en línea, batalla con presupuesto de media, vender repetidos por dinero según media (tienda de carreras), minijuego "¿más o menos?".
- Fotos reales de Wikimedia Commons añadidas a diario, priorizando los coches más vistos en calles españolas.
- Diseño estilo garaje/taller; cada carta con estilo según la época del coche.
- Circuitos con trazados reales.
- Modo carreras: circuito, resistencia, rally, off-road; km, experiencia de piloto, clima, paradas en boxes, cartas de piezas/mantenimiento y más adelante modificaciones.
  - ⏸️ De momento OCULTO por deseo de Pedro (10-11-2026). Interruptor `const MODO_CARRERAS=false` en `index.html`: oculta la pestaña, las horas de taller, las piezas en sobres, los km y el estado de las cartas. El código sigue ahí; poner `true` para recuperarlo.
- Intercambiar solo cartas repetidas con otras personas. ✅ (mercadillo)
- Jugar en línea contra otras personas. ✅ (06-12-2026, con código de partida)
- Convertirla en app móvil descargable (iPhone/Android).

## Forma de trabajar
- **Lista de lo que Pedro tiene que subir a Supabase: `PENDIENTE-SUPABASE.md`.** Cada vez que se cree o cambie un SQL o una función de Supabase, apuntarlo ahí (en su orden). Cuando Pedro diga que lo ha subido, quitarlo de la lista.
- Cambios pequeños, uno cada vez, y comprobar en el navegador antes de seguir.
- Hacer commit en git después de cada cambio que funcione, con mensajes en español.
- Antes de cambios grandes (partir el index.html en archivos, montar backend), proponer el plan y esperar el OK de Pedro.
