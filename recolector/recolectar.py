"""Recoge sentencias, jurisprudencia y noticias judiciales de República Dominicana.

  python recolector/recolectar.py               -> lo nuevo
  python recolector/recolectar.py --historico   -> noticias desde "noticias_desde" (config.json)

Usa la librería estándar y PyMuPDF (pip install pymupdf) para leer los PDF de la Suprema Corte.
Cada fuente es independiente: si una falla se avisa y se conserva lo que ya había de ella.
"""
import argparse, hashlib, html, json, re, sys, time, unicodedata
import urllib.error, urllib.parse, urllib.request
import xml.etree.ElementTree as ET
from concurrent.futures import ThreadPoolExecutor
from datetime import date, datetime, timedelta, timezone
from email.utils import parsedate_to_datetime
from pathlib import Path

import pymupdf

import archivo

RAIZ = Path(__file__).resolve().parent.parent
CFG = json.loads((RAIZ / "recolector/config.json").read_text(encoding="utf-8"))
SALIDA = RAIZ / "web/datos/noticias.json"
TC = "https://www.tribunalconstitucional.gob.do"
SCJ = "https://consultasentenciascj.poderjudicial.gob.do/Home/GetExpedientes"
PJ = "https://poderjudicial.gob.do/wp-json/wp/v2/"
RD = timezone(timedelta(hours=-4))


def plano(t):
    t = unicodedata.normalize("NFD", t.lower())
    return "".join(c for c in t if unicodedata.category(c) != "Mn")


def limpiar(t):
    t = re.sub(r"<[^>]+>", " ", html.unescape(t or ""))
    return re.sub(r"\s+", " ", html.unescape(t)).strip()


def aviso(*t):
    print("FALLO", *t, file=sys.stderr)


def descargar(url, datos=None, intentos=2, espera=30):
    for i in range(intentos):
        try:
            cuerpo = urllib.parse.urlencode(datos).encode() if datos else None
            pet = urllib.request.Request(url, cuerpo, {"User-Agent": "Mozilla/5.0 (compatible; RSSReader/1.0)"})
            with urllib.request.urlopen(pet, timeout=espera) as r:
                return r.read()
        except OSError as e:
            if i == intentos - 1 or getattr(e, "code", 0) in (400, 403, 404):
                raise
            time.sleep(15 if getattr(e, "code", 0) == 429 else 2)


def dominio(url):
    return (urllib.parse.urlparse(url).hostname or "").removeprefix("www.")


def es_de(dom, lista):
    return any(dom == d or dom.endswith("." + d) for d in lista)


def huella(*partes):
    return hashlib.sha256("|".join(partes).encode()).hexdigest()[:20]


def es_policial(*textos):
    t = plano(" ".join(textos))
    t = re.sub(r"(ministerio|ministra|ministro) de (lo )?interior y policia", "", t)
    return bool(re.search(r"\bpolici(a|as|al|ales)\b", t))


def ficha(tipo, titulo, url, medio, resumen, publicada, tema, clave=None, **extra):
    return {"id": huella(tipo, clave or url), "tipo": tipo, "titulo": titulo, "url": url, "medio": medio,
            "resumen": resumen, "publicada": publicada.isoformat(), "tema": tema, "imagen": "", "criterio": "",
            "policial": es_policial(titulo, resumen), **extra}


# ---------------------------------------------------------------- Tribunal Constitucional

PROCESOS = [
    ("Amparo", r"amparo"),
    ("Suspensión de ejecución", r"suspension"),
    ("Inconstitucionalidad", r"inconstitucionalidad"),
    ("Control de tratados", r"control preventivo|tratado|convenio|acuerdo"),
    ("Hábeas data", r"habeas data"),
    ("Decisiones jurisdiccionales", r"decision(es)? jurisdiccional|sentencia|resolucion"),
]


def lista_tc(pagina):
    """Las filas de la tabla oficial: número, fecha, referencia y de qué trata."""
    for fila in re.findall(r"<tr[^>]*>(.*?)</tr>", pagina, re.S):
        c = [limpiar(x) for x in re.findall(r"<td[^>]*>(.*?)</td>", fila, re.S)]
        if len(c) < 4 or not (m := re.fullmatch(r"TC/(\d{4})/(\d\d)", c[0])):
            continue
        try:
            f = datetime.strptime(c[1], "%d-%m-%Y").replace(hour=12, tzinfo=RD)
        except ValueError:
            continue
        if f.date() < date.fromisoformat(CFG["sentencias_desde"]):
            continue
        trata = re.sub(r"^Relativ[oa]s? (a los |a las |a la |al |a )", "", c[3])
        trata = trata[:1].upper() + trata[1:]
        t = plano(trata)
        yield ficha("sentencia", f"Sentencia {c[0]}", f"{TC}/consultas/secretar%C3%ADa/sentencias/tc{m[1]}{m[2]}/",
                    "Tribunal Constitucional", trata, f, next((n for n, p in PROCESOS if re.search(p, t)), "Otros procesos"),
                    clave=c[0], referencia=c[2])


def sumario_tc(pagina):
    t = limpiar(re.sub(r"<script.*?</script>|<style.*?</style>", " ", pagina, flags=re.S))
    m = re.search(r"\bSumario (.+?) (?:Mostrar PDF|Fecha del doc)", t)
    return m[1].strip() if m else ""


def completar_sumarios(todas, maximo=16, segundos=100):
    """Busca el sumario oficial de las sentencias que involucran a la Policía, unas pocas por vez."""
    pendientes = sorted((n for n in todas.values() if n["medio"] == "Tribunal Constitucional" and n["policial"]
                         and not n["criterio"] and n.get("intentos", 0) < 4), key=lambda n: n["publicada"], reverse=True)[:maximo]
    limite = time.monotonic() + segundos

    def uno(n):
        if time.monotonic() > limite:
            return
        try:
            n["criterio"] = sumario_tc(descargar(n["url"], intentos=1, espera=25).decode("utf-8", "replace"))
            n["intentos"] = n.get("intentos", 0) + 1  # las recientes pueden tardar en tener sumario
        except OSError:
            pass  # el sitio no respondió: queda para la próxima vez

    with ThreadPoolExecutor(3) as hilos:
        list(hilos.map(uno, pendientes))
    print(f"Sumarios del TC: {sum(bool(n['criterio']) for n in pendientes)} nuevos de {len(pendientes)} pendientes.")


# ---------------------------------------------------------------- Suprema Corte de Justicia

def sentencias_scj():
    """El buscador oficial. Desde el 28-dic-2026 devolvía cero resultados; se consulta por si vuelve."""
    d = {"draw": 1, "start": 0, "length": 100, "search[value]": "", "search[regex]": "false", "IdTribunal": "", "Materia": "",
         "Ano": date.today().year, "Mes": "", "IdTipoDocumento": 1, "Contenido": ""}
    filas = json.loads(descargar(SCJ, d)).get("data") or []
    for x in filas:
        try:
            f = datetime.fromisoformat(x["fechaFallo"][:10]).replace(hour=12, tzinfo=RD)
            url = x["urlBlob"] if (x.get("urlBlob") or "").startswith("https://") else SCJ.split("/Home")[0]
            partes = limpiar(x.get("involucrados"))
            yield ficha("sentencia", f"Sentencia {x['noSentencia']}", url, "Suprema Corte de Justicia",
                        ". ".join(p for p in (limpiar(x.get("descTribunal")).capitalize(), f"Partes: {partes}" if partes else "") if p),
                        f, limpiar(x.get("descMateria")).capitalize() or "Otros procesos", clave=x["noSentencia"])
        except (KeyError, TypeError, ValueError):
            continue
    print(f"Buscador de la SCJ: {len(filas)} sentencias.")


SIGLA = {"Primera Sala": "PS", "Segunda Sala": "SS", "Tercera Sala": "TS", "Salas Reunidas": "SR", "Pleno": "PL"}


def letras(t):
    return re.sub(r"[^a-z0-9]", "", plano(t.replace("\u00ad", "")))


def esta_en_la_sentencia(criterio, texto):
    """El extracto es una cita: su principio y su final deben aparecer tal cual en la sentencia.
    Así no se publica un criterio que quedó unido a otro al leer las columnas."""
    trozos = [x for x in map(letras, re.split(r"\[[^\]]*\]", criterio)) if len(x) >= 25]
    if re.search(r"\b\d{1,2}\. ?[A-ZÁÉÍÓÚÑ][^.;\[\]]{2,50}(;[^.\[\]]{2,120})?\. ?\d+(\.\d+)*\. ", criterio):
        return False  # hay otro encabezado dentro
    if not trozos or not all(x[:25] in texto and x[-25:] in texto for x in (trozos[0], trozos[-1])):
        return False
    # Y el resto también, salvo algún corte por notas al pie o cambios de página en la sentencia.
    partes = [x[i:i + 20] for x in trozos for i in range(0, len(x) - 19, 20)]
    return sum(p in texto for p in partes) >= 0.85 * len(partes)


def criterios(texto, paginas=(), url=""):
    """Los criterios del «Índice general» de Principales Decisiones: descriptores, extracto, sala, fecha y página.

    `texto` debe venir leído columna por columna. `paginas` (opcional) es el texto de cada página, para
    comprobar el enlace y sacar de ahí el número de la sentencia."""
    texto = re.sub(r"\u00ad\s*", "", re.split(r"ÍNDICE\s+GENERAL", texto)[-1])  # guion invisible de corte de línea
    lineas = [l.strip() for l in texto.replace("\f", "\n").splitlines()]
    encabezado = r"(?i)\d{1,4}|(ÍNDICE )?GENERAL|ÍNDICE|Principales decisiones de la Su.*|.*Suprema Corte de Justicia 20\d\d|(Enero|Mayo|Septiembre)?[ –-]*(Abril|Agosto|Diciembre)?( 20\d\d)?"
    lineas = [l for l in lineas if l and not re.fullmatch(encabezado, l)]
    todo = ""
    for l in lineas:  # une las palabras partidas con guion al final de la línea
        todo = todo[:-1] + l if re.search(r"[a-záéíóúñ]-$", todo) and l[0].islower() else f"{todo} {l}"
    todo = re.sub(r"\s+", " ", todo)
    # Cada criterio es «N. Descriptores. 12. Extracto. Sala. dd/mm/aaaa..... página». Se corta por los finales y se
    # exige que cada trozo empiece por un número mayor que el anterior: si las columnas se mezclaran, se descarta.
    fin = re.compile(r"(?:(Primera|Segunda|Tercera) Sala|(Salas Reunidas)|(Pleno))\.? ?(\d{1,2}) ?/ ?(\d{1,2}) ?/ ?(20\d\d)(?:[ .]*[. ](\d[\d ]{0,3}\d|\d)(?= |$)(?!\. ))?[ .]*")
    desde, ultimo = 0, 0
    for f in fin.finditer(todo):
        trozo, desde = todo[desde:f.start()].strip(" ."), f.end()
        m = re.match(r"(?:\d{1,3} )?(?:(?:Enero|Mayo|Septiembre)? ?-? ?(?:Abril|Agosto|Diciembre)(?: 20\d\d)? )?(\d{1,2})\. ?([A-ZÁÉÍÓÚÑ][^.\[\]]{2,170})\. ?(?:\d+(?:\.\d+)*\. ?)?(?=\S)", trozo)
        if not m or not ultimo < int(m[1]) <= ultimo + 4:
            continue
        ultimo = int(m[1])
        criterio = re.sub(r"([”.,;a-z])\d{1,2}(?=[ ,.;]|$)", r"\1", trozo[m.end():].strip()) + "."  # sin llamadas a notas al pie
        if len(criterio) < 80:
            continue
        sala = f"{f[1]} Sala" if f[1] else f[2] or f[3]
        pagina, numero = int((f[7] or "0").replace(" ", "")), ""
        if 0 < pagina <= len(paginas):
            n = set(re.findall(rf"SCJ-{SIGLA[sala]}-{f[6][2:]}-\d+", re.sub(r"\s*-\s*", "-", paginas[pagina - 1])))
            numero = n.pop() if len(n) == 1 else ""  # si la página muestra dos números, no se adivina
        if paginas:
            # Solo las páginas de esa sentencia: hasta donde empieza otra con número distinto.
            suyas = paginas[pagina - 1:pagina + 150] if pagina else []
            tope = next((i for i, p in enumerate(suyas) if i and re.search(r"Yo, César José|EN NOMBRE DE LA REPÚBLICA", p, re.I)
                         and i > 1), len(suyas))
            if not esta_en_la_sentencia(criterio, letras(" ".join(suyas[:tope]))):
                continue
        partes = [p.strip() for p in re.split("[;:]", m[2])]
        yield ficha("jurisprudencia", ", ".join(partes), url + (f"#page={pagina}" if pagina else ""), f"Suprema Corte, {sala}", "",
                    datetime(int(f[6]), int(f[5]), int(f[4]), 12, tzinfo=RD), partes[0], clave=f"{url}|{m[1]}",
                    criterio=criterio, referencia=numero, policial=es_policial(m[2], criterio))


def leer_boletin(datos):
    """(índice, páginas). El índice va a dos columnas: se lee la mitad izquierda de cada página y luego la derecha."""
    with pymupdf.open(stream=datos, filetype="pdf") as pdf:
        paginas = [p.get_text() for p in pdf]
        ini = next((i for i, t in enumerate(paginas) if re.search(r"ÍNDICE\s+GENERAL", t)), None)
        if ini is None:
            raise ValueError("el boletín no tiene índice general")
        trozos = []
        for i in range(ini, min(ini + 20, len(paginas))):
            if i > ini and re.search(r"EN NOMBRE DE|Exp(ediente|\.) núm|SUPREMA CORTE DE JUSTICIA\s", paginas[i]):
                break
            r = pdf[i].rect
            for x0, x1 in ((r.x0, r.x0 + r.width / 2), (r.x0 + r.width / 2, r.x1)):
                # Bloques de arriba abajo, sin el encabezado repetido de la página.
                bloques = pdf[i].get_text("blocks", clip=pymupdf.Rect(x0, r.y0 + r.height * 0.06, x1, r.y1))
                trozos += [t for *_, t, _, _ in sorted(bloques, key=lambda b: b[1])]
    return "\n".join(trozos), paginas


def jurisprudencia_scj(hechos):
    """Lee los PDF oficiales de Principales Decisiones que aún no se han procesado."""
    pagina = json.loads(descargar(PJ + "pages?slug=decisiones-destacadas-por-los-jueces-y-juezas").decode("utf-8-sig"))
    enlaces = dict.fromkeys(re.findall(r'href="(https://poderjudicial\.gob\.do/[^"]+rincipales[-_][dD]ecisiones[^"]+\.pdf)"',
                                       pagina[0]["content"]["rendered"]))
    for u in [u for u in enlaces if u not in hechos and re.search(r"/uploads/202[5-9]/", u)][:6]:
        try:
            lista = list(criterios(*leer_boletin(descargar(u, espera=120)), url=u))
        except OSError as e:
            aviso(f"{u}: {e}")  # no se pudo bajar: se intenta la próxima vez
            continue
        except (ValueError, RuntimeError) as e:
            aviso(f"{u}: {e}")
            hechos.append(u)  # formato que no sabemos leer: no insistir
            continue
        print(f"  {u.rsplit('/', 1)[-1]}: {len(lista)} criterios, {sum(bool(n['referencia']) for n in lista)} con número de sentencia")
        hechos.append(u)
        yield from lista


# ---------------------------------------------------------------- Noticias

TEMAS = [(n, re.compile(p)) for n, p in [
    ("Tribunal Constitucional", r"tribunal constitucional|\btc\b"),
    ("Suprema Corte y Poder Judicial", r"suprema corte|\bscj\b|poder judicial|consejo del poder|escuela nacional de la judicatura|\benj\b"),
    ("Corrupción administrativa", r"corrup|\bpepca\b|antipulpo|medusa|calamar|camaleon|senasa|malversa|lavado|desfalc|estafa"),
    ("Medidas de coerción", r"coercion|prision preventiva|arresto domiciliario|garantia economica"),
    ("Condenas y absoluciones", r"\bconden|absuel|absoluc|descarg|\banos de (prision|carcel)|\bpena\b"),
    ("Leyes y códigos", r"\bcodigo|\bley(es)?\b|jurisprudencia|criterio"),
    ("Juicios y audiencias", r"juicio|audiencia|aplaz|acusaci|tribunal|corte de apelacion|apelaci|juez|jueces|jueza"),
    ("Ministerio Público", r"ministerio publico|procurad|fiscal"),
]]
JUDICIAL = re.compile(
    r"suprema corte|\bscj\b|tribunal|poder judicial|\bjuez|\bjueces|\bjueza|sentencia|\bconden(a|an|ado|ados|ada|ado?s a)\b|coercion|"
    r"prision preventiva|\bjuicio|casacion|ministerio publico|procuradur|procurador|fiscalia|\bfiscal(es)? (general|de|del|titular)\b|"
    r"corte de apelacion|jurisprud|absuel|absoluc|imputad|codigo penal|habeas|recurso de amparo|constitucional|colegio de abogados|"
    r"magistrad|judicatura|anos de (prision|carcel)|judicial")
EXTRANJERO = re.compile(
    r"hondur|urugua|\bpanam|colombi|ecuador|\bperu|bolivi|paragua|nicaragu|guatemal|el salvador|mexic|argentin|\bchile|venezol|venezuela|"
    r"espan|haiti|puerto rico|brasil|francia|frances|israel|\bgaza|rusia|ucrania|trump|maduro|bukele|petro\b|\bee\. ?uu|\beeuu|\busa\b|"
    r"estados unidos|nueva york|miami|florida|texas|juez federal|corte federal|tribunal supremo|audiencia nacional|corte penal internacional|"
    r"\bchina|\bjapon|corea|\biran|italia|alemania|reino unido|costa rica|\bcuba|bronx|madrid|mundial|bolsonaro|\bel supremo\b|\blula\b|putin|zelensk")
MEDIOS = {plano(k): v for k, v in CFG["nombres_medios"].items()}


def fecha(t):
    try:
        f = parsedate_to_datetime(t)
    except (TypeError, ValueError):
        try:
            f = datetime.fromisoformat((t or "").replace("Z", "+00:00"))
        except ValueError:
            return None
    return f if f.tzinfo else f.replace(tzinfo=timezone.utc)


def foto_valida(u):
    u = html.unescape(u or "").strip()
    return u if u.startswith("https://") and not re.search(r"\.(gif|svg)(\?|$)|logo|avatar|emoji", u, re.I) else ""


def foto_de_item(it):
    for e in it.iter():
        if e.tag.rsplit("}", 1)[-1] in ("content", "thumbnail", "enclosure") and e.get("url") and \
                not (e.get("type") or e.get("medium") or "image").startswith(("video", "audio", "application")):
            if f := foto_valida(e.get("url")):
                return f
    for e in it.iter():
        if m := re.search(r'<img[^>]+src=["\']([^"\']+)', e.text or ""):
            if f := foto_valida(m[1]):
                return f
    return ""


def noticia(titulo, url, medio, dom, resumen, publicada, imagen=""):
    """La noticia clasificada, o None si no es judicial o no es de República Dominicana."""
    if not url.startswith(("http://", "https://")) or not titulo or not publicada or es_de(dom, CFG["dominios_excluidos"]):
        return None
    t = plano(titulo)
    dominicana = "dominican" in t or bool(re.search(r"\brd\b", t))
    oficial = es_de(dom, CFG["oficiales"])
    if not (oficial or dom.endswith(".do") or es_de(dom, CFG["dominios_dominicanos"]) or dominicana):
        return None
    if not oficial and (not JUDICIAL.search(t) or EXTRANJERO.search(t) and not dominicana):
        return None
    if publicada.date() < date.fromisoformat(CFG["noticias_desde"]) or publicada > datetime.now(timezone.utc) + timedelta(hours=12):
        return None
    resumen = resumen if len(resumen) <= 220 else resumen[:220].rsplit(" ", 1)[0] + "…"
    n = ficha("noticia", titulo, url, medio, resumen, publicada, next((n for n, p in TEMAS if p.search(t)), "Otras"),
              clave=re.sub(r"\W+", " ", t).strip() + "|" + dom)
    n["imagen"] = imagen
    return n


def leer_feed(xml, medio=None):
    for it in ET.fromstring(xml.strip()).iter("item"):
        titulo, url, f = limpiar(it.findtext("title")), (it.findtext("link") or "").strip(), fecha(it.findtext("pubDate"))
        if medio:
            n = noticia(titulo, url, medio, dominio(url), limpiar(it.findtext("description")), f, foto_de_item(it))
        else:  # Google Noticias: el titular termina en " - Medio"
            s = it.find("source")
            if s is None:
                continue
            nombre = limpiar(s.text)
            n = noticia(titulo.removesuffix(" - " + nombre), url, MEDIOS.get(plano(nombre), nombre), dominio(s.get("url", "")), "", f)
        if n:
            yield n


def leer_wordpress(sitio, medio, busqueda, desde):
    for pagina in range(1, 9):
        q = {"per_page": 50, "page": pagina, "after": f"{desde}T00:00:00", "_embed": "wp:featuredmedia",
             "_fields": "title,link,date_gmt,excerpt,_links,_embedded"}
        if busqueda:
            q["search"] = busqueda
        try:
            notas = json.loads(descargar(f"https://{sitio}/wp-json/wp/v2/posts?{urllib.parse.urlencode(q)}", intentos=1).decode("utf-8-sig"))
        except urllib.error.HTTPError as e:
            if e.code == 400 and pagina > 1:
                return
            raise
        if not isinstance(notas, list):
            raise ValueError("respuesta inesperada")
        for x in notas:
            try:
                texto = lambda c: limpiar(c["rendered"] if isinstance(c, dict) else c)
                m = (x.get("_embedded", {}).get("wp:featuredmedia") or [{}])[0]
                tam = (m.get("media_details") or {}).get("sizes") or {}
                foto = next((tam[k]["source_url"] for k in ("medium", "medium_large") if k in tam), m.get("source_url"))
                n = noticia(texto(x["title"]), x["link"], medio, dominio(x["link"]), texto(x.get("excerpt") or ""),
                            fecha(x["date_gmt"]), foto_valida(foto))
            except (KeyError, TypeError, AttributeError, IndexError):
                continue
            if n:
                yield n
        if len(notas) < 50:
            return


def google(consulta):
    return "https://news.google.com/rss/search?" + urllib.parse.urlencode({"q": consulta, "hl": "es-419", "gl": "DO", "ceid": "DO:es-419"})


def trabajos_noticias(historico):
    hoy = date.today()
    if historico:
        d = date.fromisoformat(CFG["noticias_desde"])
        while d <= hoy:
            fin = d + timedelta(days=7)
            for b in CFG["busquedas"]:
                yield f"Google {d} {b}", lambda u=google(f"{b} after:{d - timedelta(days=1)} before:{fin}"): list(leer_feed(descargar(u)))
            d = fin
    else:
        for b in CFG["busquedas"]:
            yield f"Google {b}", lambda u=google(f"{b} when:3d"): list(leer_feed(descargar(u)))
    for medio, url in CFG["rss"].items():
        yield medio, lambda u=url, m=medio: list(leer_feed(descargar(u), m))
    desde = CFG["noticias_desde"] if historico else str(hoy - timedelta(days=3))
    for sitio, (medio, b) in CFG["wordpress"].items():
        # El Poder Judicial publica poco: siempre se mira todo el período.
        ini = CFG["noticias_desde"] if not b else desde
        yield f"WordPress {medio}", lambda s=sitio, m=medio, b=b, i=ini: list(leer_wordpress(s, m, b, i))


# ---------------------------------------------------------------- Principal

def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--historico", action="store_true")
    historico = ap.parse_args().historico
    previo = json.loads(SALIDA.read_text(encoding="utf-8")) if SALIDA.exists() else {}
    todas = {n["id"]: n for n in previo.get("noticias", [])}
    antes, pdfs = len(todas), previo.get("pdfs", [])
    ahora = datetime.now(timezone.utc)
    # La lista del TC pesa 1,4 MB y su sitio es lento: basta con pedirla cada 3 horas.
    toca_tc = historico or ahora - datetime.fromisoformat(previo.get("tc_leido", "2000-01-01T00:00:00+00:00")) > timedelta(hours=3)
    tc_leido = previo.get("tc_leido", "2000-01-01T00:00:00+00:00")

    trabajos = list(trabajos_noticias(historico))
    trabajos += [("Buscador SCJ", lambda: list(sentencias_scj())), ("Principales decisiones SCJ", lambda: list(jurisprudencia_scj(pdfs)))]
    if toca_tc:
        trabajos.append(("Tribunal Constitucional", lambda: list(lista_tc(
            descargar(f"{TC}/consultas/secretar%C3%ADa/sentencias/", intentos=3, espera=60).decode("utf-8", "replace")))))
    es_google = [n.startswith("Google") for n, _ in trabajos]
    with ThreadPoolExecutor(2) as lentos, ThreadPoolExecutor(8) as rapidos:  # Google, de dos en dos
        futuros = [(lentos if g else rapidos).submit(f) for g, (_, f) in zip(es_google, trabajos)]
    fallos = 0
    for (nombre, _), fut in zip(trabajos, futuros):
        try:
            nuevas = fut.result()
        except Exception as e:  # una fuente rota nunca debe detener a las demás
            aviso(f"{nombre}: {type(e).__name__} {e}")
            fallos += 1
            continue
        if nombre == "Tribunal Constitucional":
            print(f"Tribunal Constitucional: {len(nuevas)} sentencias en la lista.")
            if nuevas:
                tc_leido = ahora.isoformat()
        for n in nuevas:
            vieja = todas.get(n["id"])
            if vieja:
                if "news.google.com" in n["url"] and "news.google.com" not in vieja["url"]:
                    continue
                n["imagen"] = n["imagen"] or vieja["imagen"]
                n["criterio"] = n["criterio"] or vieja["criterio"]
                if "intentos" in vieja:
                    n["intentos"] = vieja["intentos"]
            todas[n["id"]] = n
    if fallos == len(trabajos):
        sys.exit("Ninguna fuente respondió; no se cambió nada.")
    completar_sumarios(todas)
    lista = sorted(todas.values(), key=lambda n: (n["publicada"], n["titulo"]), reverse=True)
    SALIDA.parent.mkdir(parents=True, exist_ok=True)
    SALIDA.write_text(json.dumps({"actualizado": ahora.isoformat(), "tc_leido": tc_leido, "pdfs": pdfs, "noticias": lista},
                                 ensure_ascii=False, indent=0), encoding="utf-8")
    if toca_tc:
        try:
            archivo.actualizar(SALIDA.parent / "archivo", datetime.now(RD).date())
        except Exception as e:
            aviso(f"Archivo de sentencias: {type(e).__name__} {e}")
        try:
            archivo.actualizar_juristeca(SALIDA.parent, datetime.now(RD).date())
        except Exception as e:  # si el sitio limita el acceso, se deja para mañana
            aviso(f"Juristeca: {type(e).__name__} {e}")
    print(f"{len(lista)} en total ({len(lista) - antes} nuevas), {fallos} de {len(trabajos)} fuentes fallaron.")


if __name__ == "__main__":
    main()
