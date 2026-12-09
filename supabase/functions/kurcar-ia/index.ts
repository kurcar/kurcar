// KURCAR: función de Supabase que hace de puente entre el juego y la IA de Google (Gemini).
// El juego le manda las instrucciones y la foto; ella se las pasa a Gemini con la clave secreta
// (que NUNCA va en el navegador) y devuelve la respuesta en JSON.
//
// Ajustes (Supabase → Edge Functions → Secrets):
//   GEMINI_API_KEY  (obligatorio) la clave gratis de Google AI Studio.
//   GEMINI_MODELOS  (opcional) modelos a probar, en orden, separados por comas.
//
// Seguridad: solo la pueden usar jugadores con cuenta, y cada uno tiene un límite diario
// (función kurcar_ia_contar en supabase/ia.sql).

// Primero 2.5-flash sin "pensar" (contesta en segundos); los demás, de reserva.
const MODELOS = (Deno.env.get("GEMINI_MODELOS") ||
  "gemini-2.5-flash,gemini-2.5-flash-lite,gemini-flash-latest,gemini-flash-lite-latest")
  .split(",").map((m) => m.trim()).filter(Boolean);

const CORS = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};
const responder = (cuerpo: unknown, estado = 200) =>
  new Response(JSON.stringify(cuerpo), { status: estado, headers: { ...CORS, "Content-Type": "application/json" } });
const fallo = (code: string, estado: number, detalle = "") => responder({ ok: false, code, detalle }, estado);

// Saca el primer objeto/lista JSON de un texto (por si la IA añade algo alrededor).
function leerJSON(t: string): unknown {
  const limpio = t.trim().replace(/^```(?:json)?\s*/i, "").replace(/```\s*$/, "");
  try { return JSON.parse(limpio); } catch (_) { /* sigue */ }
  const a = limpio.search(/[{[]/), b = Math.max(limpio.lastIndexOf("}"), limpio.lastIndexOf("]"));
  if (a >= 0 && b > a) return JSON.parse(limpio.slice(a, b + 1));
  throw new Error("sin_json");
}

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: CORS });
  if (req.method !== "POST") return fallo("metodo", 405);

  const clave = Deno.env.get("GEMINI_API_KEY");
  if (!clave) return fallo("sin_clave_google", 500);

  // 1) ¿Es un jugador con cuenta? ¿Le quedan usos hoy? (lo comprueba la base de datos)
  const token = (req.headers.get("authorization") || "").replace(/^Bearer\s+/i, "");
  const apikey = req.headers.get("apikey") || Deno.env.get("SUPABASE_ANON_KEY") || "";
  if (!token || token === apikey) return fallo("sin_cuenta", 401);
  const cuenta = await fetch(`${Deno.env.get("SUPABASE_URL")}/rest/v1/rpc/kurcar_ia_contar`, {
    method: "POST",
    headers: { apikey, Authorization: `Bearer ${token}`, "Content-Type": "application/json" },
    body: "{}",
  });
  if (!cuenta.ok) {
    const t = await cuenta.text();
    if (/limite_diario/.test(t)) return fallo("limite_diario", 429);
    return fallo("sin_cuenta", 401, t.slice(0, 200));
  }
  const quedan = await cuenta.json();

  // 2) Comprobar lo que manda el juego
  let datos: { prompt?: unknown; imagenes?: unknown; buscar?: unknown };
  try { datos = await req.json(); } catch (_) { return fallo("peticion", 400); }
  const prompt = typeof datos.prompt === "string" ? datos.prompt : "";
  const imagenes = Array.isArray(datos.imagenes) ? datos.imagenes : [];
  // buscar = que Gemini pueda buscar en Google (para comprobar fichas técnicas). Gratis hasta un límite diario de Google.
  const buscar = datos.buscar === true;
  if (!prompt || prompt.length > 30000 || imagenes.length > 2) return fallo("peticion", 400);
  const partes: unknown[] = [];
  for (const im of imagenes) {
    const mime = String(im?.mime || ""), b64 = String(im?.datos || "");
    if (!/^image\/(jpeg|png|webp)$/.test(mime) || !b64 || b64.length > 6_000_000) return fallo("peticion", 400);
    partes.push({ inline_data: { mime_type: mime, data: b64 } });
  }
  partes.push({ text: prompt }); // Google recomienda poner la foto antes del texto

  // 3) Preguntar a Gemini, probando los modelos en orden si uno falla, no existe, está saturado o tarda.
  //    Supabase corta a los ~150 s, así que cada intento tiene un tope y hay un tope total.
  const inicio = Date.now(), TOTAL = 110_000;
  let ultimo = "";
  const pedir = async (modelo: string, sinPensar: boolean, conBusqueda = false) => {
    const queda = TOTAL - (Date.now() - inicio);
    if (queda < 8000) throw new Error("tiempo_total");
    const corta = new AbortController(), t = setTimeout(() => corta.abort(), Math.min(55_000, queda));
    try {
      return await fetch(`https://generativelanguage.googleapis.com/v1beta/models/${modelo}:generateContent`, {
        method: "POST",
        signal: corta.signal,
        headers: { "x-goog-api-key": clave, "Content-Type": "application/json" },
        body: JSON.stringify({
          contents: [{ role: "user", parts: partes }],
          // con la búsqueda de Google no se puede exigir formato JSON: el JSON se saca del texto (leerJSON)
          ...(conBusqueda ? { tools: [{ google_search: {} }] } : {}),
          generationConfig: {
            ...(conBusqueda ? {} : { responseMimeType: "application/json" }), temperature: 0.4,
            ...(sinPensar ? { thinkingConfig: { thinkingBudget: 0 } } : {}),
          },
        }),
      });
    } finally { clearTimeout(t); }
  };
  for (const modelo of MODELOS) {
    let r: Response;
    try {
      const sinPensar = /2\.5-flash/.test(modelo);
      r = await pedir(modelo, sinPensar, buscar);
      // si ese modelo no acepta la búsqueda o la cuota de búsquedas se ha gastado, se repite sin buscar
      if (buscar && (r.status === 400 || r.status === 429)) {
        const t = await r.clone().text();
        if (/search|tool|grounding|quota|RESOURCE_EXHAUSTED/i.test(t)) r = await pedir(modelo, sinPensar, false);
      }
      // si ese modelo no acepta lo de "no pensar", se repite sin ello
      if (r.status === 400) {
        const t = await r.clone().text();
        if (/thinking/i.test(t)) r = await pedir(modelo, false, buscar);
      }
    } catch (e) {
      ultimo = `${modelo}: ${String((e as Error)?.name === "AbortError" ? "tardó demasiado" : (e as Error)?.message || e)}`;
      if (/tiempo_total/.test(ultimo)) break;
      continue;
    }
    if (r.ok) {
      const j = await r.json();
      const texto = (j?.candidates?.[0]?.content?.parts || [])
        .filter((p: { text?: string; thought?: boolean }) => typeof p.text === "string" && !p.thought)
        .map((p: { text: string }) => p.text).join("");
      try {
        return responder({ ok: true, json: leerJSON(texto), modelo, quedan });
      } catch (_) {
        ultimo = `${modelo}: respuesta sin JSON (${j?.candidates?.[0]?.finishReason || "?"})`;
        continue;
      }
    }
    const t = await r.text();
    ultimo = `${modelo}: ${r.status} ${t.slice(0, 300)}`;
    // Clave mala o sin permiso: no sirve probar otro modelo
    if (r.status === 403 || /API_KEY_INVALID|API key not valid/i.test(t)) return fallo("clave_google", 502, ultimo);
    // 404 = ese modelo no existe; 429 = cuota gastada; 5xx = saturado → probar el siguiente
    // cualquier otro fallo: probar el siguiente modelo
    continue;
  }
  return fallo(/ 429 /.test(ultimo) ? "cuota_google" : "google", 503, ultimo);
});
