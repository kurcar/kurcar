// KURCAR: "service worker" (ayudante de la app instalada).
// - La página siempre se pide a internet primero, para tener la última versión; si no hay conexión, se usa la guardada.
// - Las fotos, iconos y la librería se guardan para que carguen rápido y sin gastar datos.
// - Nunca toca lo que va a Supabase ni a otras webs (cuentas, cartas, IA): eso va siempre directo.
const VERSION = "kurcar-v2";

self.addEventListener("install", (e) => {
  e.waitUntil(caches.open(VERSION).then((c) => c.addAll(["./", "index.html", "manifest.webmanifest", "vendor/supabase-js-2.118.0.js", "iconos/icono-192.png"])).catch(() => {}));
  self.skipWaiting();
});

self.addEventListener("activate", (e) => {
  e.waitUntil(caches.keys().then((ks) => Promise.all(ks.filter((k) => k !== VERSION).map((k) => caches.delete(k)))).then(() => self.clients.claim()));
});

self.addEventListener("fetch", (e) => {
  const req = e.request;
  if (req.method !== "GET") return;
  const url = new URL(req.url);
  if (url.origin !== self.location.origin) return; // Supabase, fuentes, etc.: sin tocar

  const esPagina = req.mode === "navigate" || url.pathname.endsWith(".html") || url.pathname.endsWith("/");
  if (esPagina || url.pathname.endsWith(".webmanifest")) {
    // red primero
    e.respondWith(fetch(req).then((r) => {
      if (r.ok) { const copia = r.clone(); caches.open(VERSION).then((c) => c.put(req, copia)); }
      return r;
    }).catch(() => caches.match(req).then((r) => r || caches.match("index.html"))));
    return;
  }
  if (/\/(photos|iconos|vendor)\//.test(url.pathname)) {
    // guardado primero (estos archivos no cambian; si cambian, cambia su nombre)
    e.respondWith(caches.match(req).then((g) => g || fetch(req).then((r) => {
      if (r.ok) { const copia = r.clone(); caches.open(VERSION).then((c) => c.put(req, copia)); }
      return r;
    })));
  }
});

// Avisos en el móvil (los manda la función de Supabase "kurcar-avisos").
self.addEventListener("push", (e) => {
  let d = {};
  try { d = e.data ? e.data.json() : {}; } catch (_) { d = { texto: e.data ? e.data.text() : "" }; }
  const titulo = String(d.titulo || "Kurcar").slice(0, 80);
  e.waitUntil(self.registration.showNotification(titulo, {
    body: String(d.texto || "").slice(0, 200),
    icon: "iconos/icono-192.png",
    badge: "iconos/icono-192.png",
    tag: String(d.etiqueta || "kurcar"),
    renotify: true,
    data: { url: "./" },
  }));
});

// Al tocar el aviso: si Kurcar ya está abierto se pone delante; si no, se abre.
self.addEventListener("notificationclick", (e) => {
  e.notification.close();
  e.waitUntil(self.clients.matchAll({ type: "window", includeUncontrolled: true }).then((ws) => {
    for (const w of ws) if ("focus" in w) return w.focus();
    return self.clients.openWindow(new URL("./", self.registration.scope).href);
  }));
});
