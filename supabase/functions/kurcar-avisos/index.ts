// KURCAR: función de Supabase que manda los avisos al móvil (notificaciones "push").
//
// La llama el juego cuando un jugador mueve en una partida en línea o acepta un cambio del
// mercadillo. Ella pregunta a la base de datos a quién hay que avisar (kurcar_aviso_preparar,
// supabase/avisos.sql) y le manda el aviso a sus móviles.
//
// No hace falta poner ninguna clave: la primera vez crea sola las llaves con las que firma
// los avisos y las guarda en la base de datos (tabla kurcar_push_claves, que nadie más puede leer).
// Usa la llave de servicio que Supabase da a todas las funciones (SUPABASE_SERVICE_ROLE_KEY).
//
// Peticiones (POST, JSON):
//   {accion:"clave"}                    → {publica}: la llave pública para apuntar el móvil
//   {accion:"partida", id:"<uuid>"}     → avisa al rival si le toca
//   {accion:"oferta",  id:"<uuid>"}     → avisa al autor de la oferta aceptada

const CORS = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};
const responder = (cuerpo: unknown, estado = 200) =>
  new Response(JSON.stringify(cuerpo), { status: estado, headers: { ...CORS, "Content-Type": "application/json" } });

// ── Utilidades ───────────────────────────────────────────────────────────
const te = new TextEncoder();
export function b64u(b: ArrayBuffer | Uint8Array): string {
  const u = b instanceof Uint8Array ? b : new Uint8Array(b);
  let s = "";
  for (const x of u) s += String.fromCharCode(x);
  return btoa(s).replace(/\+/g, "-").replace(/\//g, "_").replace(/=+$/, "");
}
export function deB64u(s: string): Uint8Array {
  s = s.replace(/-/g, "+").replace(/_/g, "/");
  while (s.length % 4) s += "=";
  const t = atob(s), u = new Uint8Array(t.length);
  for (let i = 0; i < t.length; i++) u[i] = t.charCodeAt(i);
  return u;
}
function juntar(...partes: Uint8Array[]): Uint8Array {
  const n = partes.reduce((a, p) => a + p.length, 0), r = new Uint8Array(n);
  let i = 0;
  for (const p of partes) { r.set(p, i); i += p.length; }
  return r;
}
async function hkdf(sal: Uint8Array, ikm: Uint8Array, info: Uint8Array, largo: number): Promise<Uint8Array> {
  const k = await crypto.subtle.importKey("raw", ikm, "HKDF", false, ["deriveBits"]);
  return new Uint8Array(await crypto.subtle.deriveBits({ name: "HKDF", hash: "SHA-256", salt: sal, info }, k, largo * 8));
}

// ── Llaves VAPID (firma de Kurcar) ─────────────────────────────────────
export async function llavesNuevas(): Promise<{ publica: string; privada: JsonWebKey }> {
  const par = await crypto.subtle.generateKey({ name: "ECDSA", namedCurve: "P-256" }, true, ["sign", "verify"]) as CryptoKeyPair;
  return { publica: b64u(await crypto.subtle.exportKey("raw", par.publicKey)), privada: await crypto.subtle.exportKey("jwk", par.privateKey) };
}
async function firmaVapid(endpoint: string, publica: string, privada: JsonWebKey): Promise<string> {
  const aud = new URL(endpoint).origin;
  const cab = b64u(te.encode(JSON.stringify({ typ: "JWT", alg: "ES256" })));
  const cue = b64u(te.encode(JSON.stringify({ aud, exp: Math.floor(Date.now() / 1000) + 12 * 3600, sub: "https://kurcar.github.io/kurcar/" })));
  const k = await crypto.subtle.importKey("jwk", privada, { name: "ECDSA", namedCurve: "P-256" }, false, ["sign"]);
  const f = await crypto.subtle.sign({ name: "ECDSA", hash: "SHA-256" }, k, te.encode(cab + "." + cue));
  return `vapid t=${cab}.${cue}.${b64u(f)}, k=${publica}`;
}

// ── Cifrado del mensaje (RFC 8291, "aes128gcm") ──────────────────────────
export async function cifrar(texto: string, p256dh: string, auth: string): Promise<Uint8Array> {
  const uaPub = deB64u(p256dh), secreto = deB64u(auth);
  const par = await crypto.subtle.generateKey({ name: "ECDH", namedCurve: "P-256" }, true, ["deriveBits"]) as CryptoKeyPair;
  const asPub = new Uint8Array(await crypto.subtle.exportKey("raw", par.publicKey));
  const suya = await crypto.subtle.importKey("raw", uaPub, { name: "ECDH", namedCurve: "P-256" }, false, []);
  const ecdh = new Uint8Array(await crypto.subtle.deriveBits({ name: "ECDH", public: suya }, par.privateKey, 256));
  const ikm = await hkdf(secreto, ecdh, juntar(te.encode("WebPush: info\0"), uaPub, asPub), 32);
  const sal = crypto.getRandomValues(new Uint8Array(16));
  const cek = await hkdf(sal, ikm, te.encode("Content-Encoding: aes128gcm\0"), 16);
  const nonce = await hkdf(sal, ikm, te.encode("Content-Encoding: nonce\0"), 12);
  const k = await crypto.subtle.importKey("raw", cek, "AES-GCM", false, ["encrypt"]);
  const claro = juntar(te.encode(texto), new Uint8Array([2]));
  const cifrado = new Uint8Array(await crypto.subtle.encrypt({ name: "AES-GCM", iv: nonce }, k, claro));
  const cab = new Uint8Array(21);
  cab.set(sal, 0);
  new DataView(cab.buffer).setUint32(16, 4096);
  cab[20] = asPub.length;
  return juntar(cab, asPub, cifrado);
}

type Sub = { endpoint: string; p256dh: string; auth: string };
export async function mandar(sub: Sub, mensaje: unknown, llaves: { publica: string; privada: JsonWebKey }): Promise<number> {
  const cuerpo = await cifrar(JSON.stringify(mensaje), sub.p256dh, sub.auth);
  const r = await fetch(sub.endpoint, {
    method: "POST",
    headers: {
      Authorization: await firmaVapid(sub.endpoint, llaves.publica, llaves.privada),
      "Content-Encoding": "aes128gcm",
      "Content-Type": "application/octet-stream",
      TTL: "86400",
      Urgency: "high",
    },
    body: cuerpo,
  });
  await r.body?.cancel();
  return r.status;
}

// ── La función ───────────────────────────────────────────────────────────
const env = (k: string) => (typeof Deno !== "undefined" ? Deno.env.get(k) : undefined) || "";

async function rpc(nombre: string, args: unknown): Promise<unknown> {
  const llave = env("SUPABASE_SERVICE_ROLE_KEY");
  const h: Record<string, string> = { apikey: llave, "Content-Type": "application/json" };
  if (llave.startsWith("eyJ")) h.Authorization = `Bearer ${llave}`;
  const r = await fetch(`${env("SUPABASE_URL")}/rest/v1/rpc/${nombre}`, { method: "POST", headers: h, body: JSON.stringify(args) });
  if (!r.ok) throw new Error(`${nombre}: ${r.status} ${(await r.text()).slice(0, 200)}`);
  const t = await r.text();
  return t ? JSON.parse(t) : null;
}

async function llaves(): Promise<{ publica: string; privada: JsonWebKey }> {
  const hay = await rpc("kurcar_push_llaves", {}) as { publica: string; privada: JsonWebKey } | null;
  if (hay && hay.publica) return hay;
  const n = await llavesNuevas();
  // si dos llegan a la vez, se queda la primera que se guardó
  return await rpc("kurcar_push_llaves", { publica: n.publica, privada: n.privada }) as { publica: string; privada: JsonWebKey };
}

async function quienEs(req: Request): Promise<string | null> {
  const token = (req.headers.get("authorization") || "").replace(/^Bearer\s+/i, "");
  const apikey = req.headers.get("apikey") || env("SUPABASE_ANON_KEY");
  if (!token || token === apikey) return null;
  const r = await fetch(`${env("SUPABASE_URL")}/auth/v1/user`, { headers: { apikey, Authorization: `Bearer ${token}` } });
  if (!r.ok) return null;
  const u = await r.json();
  return typeof u?.id === "string" ? u.id : null;
}

const UUID = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;

export async function atender(req: Request): Promise<Response> {
  if (req.method === "OPTIONS") return new Response("ok", { headers: CORS });
  if (req.method !== "POST") return responder({ ok: false, code: "metodo" }, 405);
  let d: { accion?: string; id?: string };
  try { d = await req.json(); } catch (_) { return responder({ ok: false, code: "peticion" }, 400); }
  try {
    if (d.accion === "clave") return responder({ ok: true, publica: (await llaves()).publica });

    if (d.accion !== "partida" && d.accion !== "oferta" && d.accion !== "regalo") return responder({ ok: false, code: "accion" }, 400);
    if (!UUID.test(String(d.id || ""))) return responder({ ok: false, code: "id" }, 400);
    const yo = await quienEs(req);
    if (!yo) return responder({ ok: false, code: "sin_cuenta" }, 401);

    const av = await rpc("kurcar_aviso_preparar", { quien: yo, tipo: d.accion, ref: d.id }) as
      { titulo: string; texto: string; etiqueta: string; subs: Sub[] } | null;
    if (!av) return responder({ ok: true, enviados: 0 });
    const ll = await llaves();
    const mensaje = { titulo: av.titulo, texto: av.texto, etiqueta: av.etiqueta, url: "./" };
    let enviados = 0;
    await Promise.all(av.subs.map(async (s) => {
      try {
        const st = await mandar(s, mensaje, ll);
        if (st === 404 || st === 410) await rpc("kurcar_push_borrar", { endpoint: s.endpoint });
        else if (st >= 200 && st < 300) enviados++;
        else console.warn("kurcar-avisos: el servicio de avisos ha dicho", st);
      } catch (e) { console.warn("kurcar-avisos: no se pudo mandar", e); }
    }));
    return responder({ ok: true, enviados });
  } catch (e) {
    console.error("kurcar-avisos:", e);
    return responder({ ok: false, code: "error" }, 500);
  }
}

if (typeof Deno !== "undefined") Deno.serve(atender);
