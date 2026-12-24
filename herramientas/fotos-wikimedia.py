# Busca fotos en Wikimedia Commons (páginas normales, sin la API) y prepara una hoja de candidatas.
# Uso: python3 herramientas/fotos-wikimedia.py candidatas lista.json carpeta  (lista = [["Marca Modelo","búsqueda"],...]);
# mirar las miniaturas, apuntar la elegida en elegidas.json ({"Marca Modelo": número}) y luego
# PAUSA=4 python3 herramientas/fotos-wikimedia.py bajar elegidas.json carpeta/candidatas.json destino fotos.json
# La API de Wikimedia (api.php) y thumb.wikimedia.org fallan desde la nube: por eso se leen las páginas normales.
import re, sys, json, time, html, urllib.request, urllib.parse, os
UA = "KurcarCardGame/1.0 (https://github.com/kurcar/kurcar)"
BASE = "https://commons.wikimedia.org"
PAUSA = float(os.environ.get("PAUSA", "0.8"))
def get(url, binary=False, tries=4):
    for i in range(tries):
        try:
            r = urllib.request.urlopen(urllib.request.Request(url, headers={"User-Agent": UA}), timeout=40)
            d = r.read(); time.sleep(PAUSA); return d if binary else d.decode("utf-8", "replace")
        except Exception as e:
            err = e; time.sleep((45 if "429" in str(e) else 3) * (i + 1))
    raise err
MALO = re.compile(r"interior|engine|motor|cockpit|dashboard|badge|logo|emblem|wheel|rear|heck|tail|detail|model|(?<![a-z])toys?(?![a-z])|scale|lego|1-24|1-43|1-18|seat_belt|steering|crash|wreck|damaged|svg|drawing|sketch|brochure|ad_|advert|poster|stamp|key|seats|trunk|boot|light|lamp|grille|museum_sign|plate", re.I)
def buscar(q, n=6):
    # 15-12-2026: "filetype:bitmap" a veces no devuelve nada en Commons; si pasa, se prueba con "filetype:jpg"
    enlaces = []
    for tipo in ("bitmap", "jpg"):
        for intento in range(5):
            h = get(f"{BASE}/w/index.php?search={urllib.parse.quote(q + ' filetype:' + tipo)}&ns6=1&fulltext=1&limit=40")
            # 24-12-2026: si Commons dice "Search is currently too busy" (con código 200), esperar y repetir
            if "too busy" not in h: break
            time.sleep(30 * (intento + 1))
        enlaces = re.findall(r'href="/wiki/(File:[^"]+)"', h)
        if enlaces: break
    vistos = []
    for t in enlaces:
        t = html.unescape(urllib.parse.unquote(t))
        if t in vistos or MALO.search(t) or not re.search(r"\.(jpe?g|png)$", t, re.I): continue
        vistos.append(t)
    return vistos[:n]
def info(t):
    h = get(f"{BASE}/wiki/{urllib.parse.quote(t.replace(' ', '_'))}")
    h2 = h.replace("&#95;", "_")
    lics = [x.strip() for x in re.findall(r'licensetpl_short"[^>]*>([^<]*)<', h2)]
    buenas = [x for x in lics if re.match(r"(CC BY|CC0|Public domain|PD)", x, re.I) and not re.search(r"NC|ND", x)]
    lic = buenas[0] if buenas else (lics[0] if lics else "")
    aut = re.search(r'id="fileinfotpl_aut"[^>]*>.*?</td>\s*<td[^>]*>(.*?)</td>', h2, re.S)
    autor = re.sub(r"\s+", " ", html.unescape(re.sub(r"<[^>]+>", "", aut.group(1)))).strip() if aut else ""
    attr = re.search(r'licensetpl_attr"[^>]*>(.*?)</span>', h2, re.S)
    if attr:
        a = re.sub(r"\s+", " ", html.unescape(re.sub(r"<[^>]+>", "", attr.group(1)))).strip()
        if a: autor = a
    autor = re.split(r"\s*(You are free|Attribution:|/ CC|CC BY|Creative Commons)", autor)[0].strip(" ,;·-")
    autor = re.sub(r"^©\s*(\d{4}\s*)?", "", autor).strip()
    return {"l": lic, "a": autor[:80], "u": f"{BASE}/wiki/{urllib.parse.quote(t.replace(' ', '_'))}"}
import hashlib
def miniatura(t, w):
    # thumb.wikimedia.org está bloqueado aquí: se pide la miniatura directamente a upload.wikimedia.org (tamaños estándar: 330, 1280)
    n = t[5:].replace(" ", "_"); m = hashlib.md5(n.encode()).hexdigest(); q = urllib.parse.quote(n)
    return get(f"https://upload.wikimedia.org/wikipedia/commons/thumb/{m[0]}/{m[:2]}/{q}/{w}px-{q}", binary=True)
if __name__ == "__main__":
    modo = sys.argv[1]
    if modo == "candidatas":   # wk.py candidatas lista.json salida_dir
        lista = json.load(open(sys.argv[2])); out = sys.argv[3]; os.makedirs(out, exist_ok=True); res = {}
        for clave, q in lista:
            try: ts = buscar(q, 4)
            except Exception as e: print("ERR", clave, e); continue
            res[clave] = ts
            for i, t in enumerate(ts):
                f = f"{out}/{re.sub(r'[^a-z0-9]+', '-', clave.lower())}_{i}.jpg"
                if not os.path.exists(f):
                    try: open(f, "wb").write(miniatura(t, 330))
                    except Exception as e: print("ERR mini", t, e)
            print(clave, len(ts), flush=True)
            # se guarda tras cada coche: si la búsqueda se corta, no se pierde lo ya encontrado
            json.dump(res, open(f"{out}/candidatas.json", "w"), ensure_ascii=False, indent=1)
        json.dump(res, open(f"{out}/candidatas.json", "w"), ensure_ascii=False, indent=1)
    if modo == "info":   # wk.py info fotos.json candidatas.json elegidas.json: vuelve a leer autor y licencia
        fotos = json.load(open(sys.argv[2])); cand = json.load(open(sys.argv[3])); eleg = json.load(open(sys.argv[4]))
        for k in fotos:
            i = eleg[k]; t = cand[k][i] if isinstance(i, int) else i
            fotos[k].update({x: y for x, y in info(t).items()}); print(k, "|", fotos[k]["l"], "|", fotos[k]["a"], flush=True)
        json.dump(fotos, open(sys.argv[2], "w"), ensure_ascii=False, indent=1)
    if modo == "bajar":   # wk.py bajar elegidas.json candidatas.json destino_dir salida.json
        eleg = json.load(open(sys.argv[2])); cand = json.load(open(sys.argv[3])); dest = sys.argv[4]; out = {}
        from PIL import Image; import io, unicodedata
        def slug(k):
            k = unicodedata.normalize("NFKD", k).encode("ascii", "ignore").decode().lower()
            return re.sub(r"[^a-z0-9]+", "-", k).strip("-")
        for clave, i in eleg.items():
            t = cand[clave][i] if isinstance(i, int) else i
            try:
                inf = info(t); data = miniatura(t, 1280)
                im = Image.open(io.BytesIO(data)).convert("RGB")
                w, h = im.size; r = 3 / 2
                if w / h > r: nw = int(h * r); im = im.crop(((w - nw) // 2, 0, (w - nw) // 2 + nw, h))
                else: nh = int(w / r); top = max(0, int((h - nh) * 0.55)); im = im.crop((0, top, w, top + nh))
                im = im.resize((960, 640), Image.LANCZOS)
                f = f"photos/{slug(clave)}.jpg"; im.save(f"{dest}/{f}", quality=82, optimize=True, progressive=True)
                out[clave] = {"f": f, "a": inf["a"], "l": inf["l"], "u": inf["u"]}
                print("ok", clave, inf["l"], "|", inf["a"], flush=True)
            except Exception as e:
                print("ERR", clave, t, e, flush=True)
        json.dump(out, open(sys.argv[5], "w"), ensure_ascii=False, indent=1)
