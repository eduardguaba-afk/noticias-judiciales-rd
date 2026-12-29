"""Archivo de sentencias: Suprema Corte (boletines judiciales), Tribunal Superior Administrativo y Tribunal Constitucional.

Cada sentencia es una lista corta, para que el archivo pese poco en el celular:
  [tribunal, número, fecha, ámbito, recurrente, recurrido, detalle, enlace]
  fecha: AAAA-MM-DD, o AAAA-MM si el boletín no deja leer el día.
Los nombres se copian como los publica cada tribunal; donde el tribunal los ocultó, quedan vacíos.
"""
import hashlib
import json
import re
import shutil
import tempfile
import unicodedata
import urllib.parse
import urllib.request
from pathlib import Path

MESES = {m: i for i, m in enumerate("enero febrero marzo abril mayo junio julio agosto septiembre octubre noviembre diciembre".split(), 1)} | {"setiembre": 9}
SALAS = {"PS": "SCJ, Primera Sala", "SS": "SCJ, Segunda Sala", "TS": "SCJ, Tercera Sala", "SR": "SCJ, Salas Reunidas", "PL": "SCJ, Pleno"}


def plano(t):
    t = unicodedata.normalize("NFD", t.lower())
    return "".join(c for c in t if unicodedata.category(c) != "Mn")


def fecha_texto(t):
    """«31 de enero de 2025», «1ro. de junio del 2005» o «treinta (30) de abril de 2025»."""
    m = re.search(r"(?<!\d)(\d{1,2})(?:ro|ero|°|º)?\.?\)?\s*(?:d[ií]as?\s*)?(?:del?\s+(?:mes\s+de\s+)?)?([a-z]+)\s*(?:,|del?)?\s*(?:a[nñ]o\s*)?(?:del?\s*)?(?:dos mil [a-z ]*\()?((?:19|20)\d\d)", plano(t))
    if m and m[2] in MESES and 1 <= int(m[1]) <= 31:
        return f"{m[3]}-{MESES[m[2]]:02}-{int(m[1]):02}"
    return ""


def ambito(materia, sala=""):
    t = plano(materia)
    for nombre, p in [
        ("Penal", r"\bpenal|crimin|correccional|extradici|habeas corpus|droga|homicid"),
        ("Laboral", r"laboral|trabajo"),
        ("Administrativo y tributario", r"administrativ|tributari|contencios|amparo|cautelar"),
        ("Tierras", r"tierra|inmobiliari|saneamiento|deslinde|litis sobre"),
        ("Disciplinario", r"disciplinari"),
        ("Constitucional", r"constitucional"),
        ("Civil y comercial", r"civil|comercial|referimiento|embargo|danos|contrato|cobro|divorcio|particion|desalojo|nulidad|alquiler|suspension"),
    ]:
        if re.search(p, t):
            return nombre
    return {"SS": "Penal", "PS": "Civil y comercial"}.get(sala, "Otros")


def nombre_limpio(t):
    """Quita restos: comas sueltas y formas societarias sin nombre que quedan donde el tribunal ocultó a la parte."""
    t = re.sub(r"\u00ad\s*", "", t)
    t = re.sub(r"([a-záéíóúñ])-\s*\n\s*([a-záéíóúñ])", r"\1\2", t)
    t = re.sub(r"\bC[AÁ]MARA (?:CIVIL|PENAL|DE TIERRAS|LABORAL)\b.*$", "", re.sub(r"\s+", " ", t)).strip(" .,;:•|")
    partes = [p.strip() for p in t.split(",")]
    vacia = lambda p: not re.search(r"[A-Za-zÁÉÍÓÚÑáéíóúñ]{2}", p) or re.fullmatch(r"(?i)(y|e|a|b|c|vs|s\.? ?r\.? ?l|s\.? ?a\.? ?s?|c\. por a|compartes?|y compartes?|e\.? ?i\.? ?r\.? ?l)\.?", p)
    if partes and all(vacia(p) for p in partes):
        return ""
    while partes and vacia(partes[0]):
        partes.pop(0)
    return re.sub(r"(, )+(?=, )", "", ", ".join(p for p in partes if p))[:260].strip(" ,;")


ROTULO = (r"(?:Sentencias? impugnadas?|Resoluci[oó]n(?:es)? impugnadas?|Ordenanzas? impugnadas?|Autos? impugnados?|Decisi[oó]n(?:es)? impugnadas?|Materias?|Recurrentes?|Recurrid[oa]s?|Abogad[oa]s?[^\n:]{0,45}"
          r"|Partes?|Intervinientes?[^\n:]{0,25}|Interviniente[^\n:]*|Demandantes?|Demandad[oa]s?|Imputad[oa]s?|Prevenid[oa]s?|Decisi[oó]n|Asunto|Ponente|Jue[zc][^\n:]{0,20}|Magistrad[^\n:]{0,25}"
          r"|Exp[^\n:]{0,20}|Sol[^\n:]{0,20}|Rcte?s?|Rcd[oa]s?|Rec\w{0,4}|Fecha|Requerid[oa]|Solicitantes?|Impetrantes?|Inculpad[oa]s?|Apelantes?|Querellantes?|Procesad[oa]s?|Accionantes?|Accionad[oa]s?|Impugnad[oa]|Tercero[^\n:]{0,20}|Compensa[^\n:]*)")
CORTE = re.compile(r"en\s+nombre\s+de\s+la\s+rep|dios,\s*patria|\bav\s*[./]|\bav\.?\s*enrique|\n\s*yo,|preside|\n\s*audiencia\s+p[uú]blica|\n\s*casa\s*\n", re.I)


def campos(texto):
    c = CORTE.search(texto)
    cab = texto[: c.start() if c else 1500]
    r = {}
    marcas = list(re.finditer(rf"(?:^|\n)[ \t•]*({ROTULO})\s*:", cab))
    for m, sig in zip(marcas, marcas[1:] + [None]):
        r.setdefault(plano(m[1])[:9], cab[m.end(): sig.start() if sig else len(cab)])
    def uno(*claves):
        return next((r[k] for k in r for c in claves if k.startswith(c)), "")
    a, b = uno("recurrente", "recurrent", "demandant", "solicitan", "accionant", "impetrant", "apelant", "querellan", "rct"), uno("recurrid", "demandad", "accionad", "interv", "requerid", "rcd")
    if not a and (p := uno("parte")):
        a, _, b = (re.split(r"(?i)(\bvs?\.)", p, maxsplit=1) + ["", ""])[:3]
    if not a:
        a = uno("imputad", "prevenid", "inculpad", "procesad", "rec")
    return nombre_limpio(a), nombre_limpio(b), nombre_limpio(uno("materia")), nombre_limpio(uno("decision"))[:120]


NUM = r"SCJ-[A-Z]{2}-\d\d-\d+"


def comienzos(b):
    """[(número, página desde 0, texto del marcador)] según el formato del boletín."""
    pags = b["p"]
    r, vistos = [], set()
    # 1) Desde abril de 2025: marcadores «Sentencia Definitiva X | Expediente | Materia | Recurso | Decisión»
    for _, t, p in b["toc"]:
        m = re.match(r"(Sentencia(?: Definitiva)?|Resoluci[oó]n|Auto)\s+(\S+)\s*\|", t)
        if m and p > 0 and not re.search(r"(?i)test|prueba", m[2]):
            r.append((m[2], p - 1, t))
    if len(r) > 5:
        return r
    # 2) Título dentro de la página: «SENTENCIA DEL 20 DE DICIEMBRE DE 2024, NÚM. X»
    r = []
    for i, t in enumerate(pags):
        for m in re.finditer(r"(?i:SENTENCIA|RESOLUCI[OÓ]N)\s+(?i:DEL?)\s+(?i:FECHA\s+)?([^\n]{0,50}?(?:19|20)\d\d)\s*[,.]?\s*(?:\n\s*)?\(?\s*(?:[Nn][ÚUúuOo][^\s\d]*|N[º°]\.?|N\.)\s*:?\s*([A-Z\d][\w./-]*)", t):
            resto = t[m.end():m.end() + 1500]
            if re.match(r"[ .]{0,3}\s*\n", resto + "\n") and re.search(r"(?:impugnad|Materia|Recurrente|Partes?)[^\n]{0,20}:", resto[:500]):
                r.append((m[2].rstrip("."), i, m[0] + "\n" + resto))
    if len(r) > 5:
        return r
    # 3) Enero a marzo de 2025: índice «SCJ-PS-25-0103 ...... 1417»
    for t in pags[:60]:
        for m in re.finditer(rf"({NUM})\s*\.{{3,}}\s*(\d+)", t):
            if m[1] not in vistos and 0 < int(m[2]) <= len(pags):
                vistos.add(m[1])
                r.append((m[1], int(m[2]) - 1, ""))
    return r


def leer_boletin(b, mes):
    """Las sentencias de un boletín mensual. `b`: {url, toc, p: texto del comienzo de cada página}."""
    for numero, i, titulo in comienzos(b):
        pags = b["p"]
        if titulo.count("|") >= 3:
            texto = pags[i]
        elif titulo:
            texto = titulo + "\n" + (pags[i + 1][:900] if i + 1 < len(pags) and not CORTE.search(titulo) else "")
        else:  # el índice puede fallar por una o dos páginas: se busca el número
            i = next((j for j in (i, i + 1, i - 1, i + 2) if 0 <= j < len(pags) and numero in re.sub(r"\s*-\s*", "-", pags[j])), None)
            if i is None:
                continue
            texto = pags[i]
        a, r, materia, decision = campos(texto)
        partes = [x.strip() for x in titulo.split("|")]
        if len(partes) >= 5:
            materia, decision = partes[2] or materia, partes[-1]
        f = fecha_texto(titulo.split("\n")[0]) if titulo and len(partes) < 3 else ""
        if not f:
            m = re.search(r"(?:hoy|en\s+fecha|a\s+los|hoy\s+d[ií]a)\s+([^;]{0,80}?(?:19|20)\d\d)[^;]{0,60}?(?:Independencia|a[nñ]os?\s+18|dicta)", re.sub(r"\s+", " ", texto + " " + (pags[i + 1][:600] if i + 1 < len(pags) else "")))
            f = fecha_texto(m[1]) if m else ""
        if not f.startswith(mes[:4]) or f[5:7] != mes[5:]:
            # Una fecha de otro mes suele ser la de la sentencia recurrida; solo se acepta la del título.
            f = f if f and titulo and len(partes) < 3 and abs(int(f[:4]) - int(mes[:4])) <= 1 else mes
        sala = (re.match(r"SCJ-([A-Z]{2})-", numero) or [0, ""])[1]
        if not sala:
            t = plano(re.sub(r"\s+", " ", re.sub(r"-\s*\n\s*", "", texto + pags[i][:300])))
            sala = next((s for s, p in (("SR", r"salas reunidas|camaras reunidas"), ("PS", r"primera (sala|camara)( civil)? de la suprema|(camara|sala) civil( y comercial)? de la suprema|• ?primera (sala|camara)"),
                                        ("SS", r"(segunda (sala|camara)|camara penal)( penal)? de la suprema|• ?segunda (sala|camara)"),
                                        ("TS", r"(tercera (sala|camara)|camara de tierras|sala de tierras)[^.]{0,110} de la suprema|• ?tercera (sala|camara)"), ("PL", r"\bpleno\b"))
                         if re.search(p, t)), "")
        yield [SALAS.get(sala, "SCJ"), numero, f, ambito(materia, sala), a, r, decision, f"#{i + 1}"]


# ---------------------------------------------------------------- Otras fuentes y escritura

TSA = "https://consultatsa.poderjudicial.gob.do/"
TC = "https://www.tribunalconstitucional.gob.do/consultas/secretar%C3%ADa/sentencias/tc"
SALA_TSA = {206: "Presidencia", 203: "Primera Sala", 204: "Segunda Sala", 205: "Tercera Sala", 241: "Cuarta Sala", 242: "Quinta Sala",
            243: "Sexta Sala", 244: "Séptima Sala", 245: "Octava Sala", 207: "Pleno"}


def fila_tsa(x):
    f = (x.get("fecha") or "")[:10]
    numero = re.sub(r"(?i)^\s*sent(encia)?\.?\s*(n[uú]m\.?|no\.?)?\s*", "", x.get("numero_Sentencia") or "").strip()
    if not re.fullmatch(r"(19|20)\d\d-\d\d-\d\d", f) or not numero:
        return None
    # Solo unos documentos se abren directamente; los demás, desde el buscador oficial.
    url = x.get("urlGuid") or ""
    url = url.replace(" ", "%20") if url.startswith("https://consultaglobal.blob.core.windows.net/") else TSA
    dos = nombre_limpio(x.get("recurrente") or ""), nombre_limpio(x.get("recurrido") or "") or nombre_limpio(x.get("impugnacion") or "")
    materia = re.sub(r"\s+", " ", x.get("desc_Materia") or "").strip().capitalize()
    sala = SALA_TSA.get(x.get("cod_Camara"))
    return ["TSA" + (f", {sala}" if sala else ""), numero, f, "Administrativo y tributario", *dos, materia, url]


def fila_tc(numero, f, trata, referencia):
    m = re.fullmatch(r"TC/(\d{4})/(\d\d)", numero)
    return ["Tribunal Constitucional", numero, f, "Constitucional", trata[:700], "", referencia, f"{TC}{m[1]}{m[2]}/"]


def leer_archivo(carpeta):
    """{(tribunal general, número, enlace): fila} de lo ya guardado, con los enlaces completos."""
    r = {}
    for a in carpeta.glob("[12]*.json"):
        j = json.loads(a.read_text(encoding="utf-8"))
        for f in j["filas"]:
            if m := re.match(r"(\d+)#(\d+)$", f[7]):
                f = f[:7] + [f"{j['urls'][int(m[1])]}#{m[2]}"]
            r[clave(f)] = f
    return r


def clave(f):
    """Los números sueltos («núm. 26») se repiten en cada mes y sala; los modernos (SCJ-SS-24-0845) son únicos."""
    if f[7].startswith("@"):  # ficha de la Juristeca: su identificador es único
        return ("Juristeca", f[7])
    if f[0].startswith("SCJ"):
        return ("SCJ", f[1]) if "-" in f[1] else ("SCJ", f[1], f[2], f[0], f[4], f[5])
    return f[0].split(",")[0], f[1], f[2][:4], f[7] if f[7] != TSA else f[4]


def misma(f):
    """Para reconocer en la Juristeca una decisión que ya se tiene. En el TSA el mismo número existe en varias salas."""
    n = re.sub(r"\W|^0+", "", f[1].upper())
    if f[0].startswith("SCJ"):  # «10-2025» lo usan a la vez el Pleno y las Salas Reunidas; los largos son únicos
        return ("SCJ", n) if len(n) > 9 else ("SCJ", n, f[2])
    return f[0], n, f[2][:4]


def anadir_nuevas(archivo, filas):
    """Suma a `archivo` las filas de la Juristeca que no estén ya; devuelve cuántas. Nunca quita ni cambia lo que hay."""
    hay, antes = {misma(f) for f in archivo.values()}, len(archivo)
    for f in filas:
        if misma(f) not in hay:
            hay.add(misma(f))
            archivo[clave(f)] = f
    return len(archivo) - antes


def guardar_archivo(carpeta, filas):
    filas = list(filas)
    completas = {misma(f) for f in filas if not f[7].startswith("@")}  # el boletín trae las partes: sustituye a la ficha
    filas = [f for f in filas if not f[7].startswith("@") or misma(f) not in completas]
    carpeta.mkdir(parents=True, exist_ok=True)
    anos = {}
    for f in filas:
        anos.setdefault(int(f[2][:4]), []).append(f)
    indice = []
    for ano in sorted(anos, reverse=True):
        lista = sorted(anos[ano], key=lambda f: (f[2], f[0], f[1], f[7]), reverse=True)
        urls = {}
        cortas = [f[:7] + [f"{urls.setdefault(m[1], len(urls))}#{m[2]}" if (m := re.match(r"(.+\.pdf)#(\d+)$", f[7])) else f[7]] for f in lista]
        texto = json.dumps({"urls": list(urls), "filas": cortas}, ensure_ascii=False, separators=(",", ":")).replace("],[", "],\n[")
        ruta = carpeta / f"{ano}.json"
        if not ruta.exists() or ruta.read_text(encoding="utf-8") != texto:
            ruta.write_text(texto, encoding="utf-8", newline="\n")
        indice.append([ano, len(lista), hashlib.sha256(texto.encode()).hexdigest()[:10]])
    return indice


# ---------------------------------------------------------------- Novedades

BOLETINES = "https://consultasentenciascj.poderjudicial.gob.do/Home/GetBoletines"
CABECERA = {"User-Agent": "Mozilla/5.0 (compatible; RSSReader/1.0)"}


def _pedir(url, datos=None, tipo=None, espera=60):
    q = urllib.request.Request(url, datos, CABECERA | ({"Content-Type": tipo} if tipo else {}))
    with urllib.request.urlopen(q, timeout=espera) as r:
        return r.read()


def boletines_publicados(ano):
    d = json.loads(_pedir(BOLETINES, f"Ano={ano}".encode()).decode("utf-8-sig"))["data"]
    return [(f"{ano}-{int(x['mesCabecera']):02}", urllib.parse.quote(x["urlCuerpo"], safe=":/%")) for x in d if x["urlCuerpo"]]


def bajar_boletin(url):
    import pymupdf

    pymupdf.TOOLS.mupdf_display_errors(False)
    with tempfile.TemporaryDirectory() as t:  # algunos pesan 500 MB: van a disco, no a la memoria
        ruta = Path(t) / "b.pdf"
        with urllib.request.urlopen(urllib.request.Request(url, headers=CABECERA), timeout=120) as r, ruta.open("wb") as f:
            shutil.copyfileobj(r, f, 1 << 20)
        with pymupdf.open(ruta) as d:
            pags = []
            for i in range(len(d)):
                pags.append(d[i].get_text()[: 3500 if i < 60 else 1800])
                if i % 200 == 0:  # sin esto, un boletín de 8,000 páginas agota la memoria
                    pymupdf.TOOLS.store_shrink(100)
            return {"url": url, "toc": d.get_toc(), "p": pags}


def tsa_del_mes(ano, mes):
    d = {"camara": "Seleccione la camara", "codcamara": "0", "materia": "Seleccione la materia", "agno": str(ano), "mes": str(mes), "busqueda": ""}
    r = _pedir(TSA + "Home/Mostrar", json.dumps(d).encode(), "application/json; charset=utf-8")
    return json.loads(r.decode("utf-8-sig")).get("data") or []


def actualizar(carpeta, hoy):
    """Añade lo que los tribunales hayan publicado desde la última vez; como mucho un boletín por vuelta."""
    ruta = carpeta / "indice.json"
    indice = json.loads(ruta.read_text(encoding="utf-8"))
    leidos, nuevas = list(indice["boletines"]), []
    for ano in (hoy.year - 1, hoy.year):
        try:
            for x in (y for m in range(1, 13) if (ano, m) <= (hoy.year, hoy.month) for y in tsa_del_mes(ano, m)):
                if f := fila_tsa(x):
                    nuevas.append(f)
        except Exception as e:
            print(f"TSA {ano}: {type(e).__name__} {e}")
    try:
        falta = [b for ano in (hoy.year - 1, hoy.year) for b in boletines_publicados(ano) if b[1] not in leidos][:1]
        for mes, url in falta:
            filas = [f[:7] + [url + f[7]] for f in leer_boletin(bajar_boletin(url), mes)]
            print(f"Boletín {mes}: {len(filas)} sentencias.")
            nuevas += filas
            leidos.append(url)
    except Exception as e:
        print(f"Boletines SCJ: {type(e).__name__} {e}")
    todas = leer_archivo(carpeta)
    antes = len(todas)
    for f in nuevas:
        todas.setdefault(clave(f), f)
    if len(todas) > antes or leidos != indice["boletines"]:
        escribir_indice(carpeta, guardar_archivo(carpeta, todas.values()), leidos)
    print(f"Archivo: {len(todas)} sentencias ({len(todas) - antes} nuevas).")


def actualizar_juristeca(datos, hoy):
    """Una vez al día: lo nuevo de la Suprema Corte y el TSA va al archivo; lo de juzgados y cortes, a su mes."""
    import juristeca

    marca = datos / "juristeca" / "leido.txt"
    if not marca.exists() or marca.read_text() == str(hoy):
        return
    archivo, grupos = leer_archivo(datos / "archivo"), {}
    enlaces = {f[7] for f in archivo.values()}
    for a in (datos / "juristeca").glob("*-*-*.json"):
        g, mes = a.stem.split("-", 1)
        if int(mes[:4]) >= hoy.year - 1:
            grupos[g, mes] = {f[7]: f for f in json.loads(a.read_text(encoding="utf-8"))["filas"]}
            enlaces |= grupos[g, mes].keys()
    conocidos = {int(e[1:]) for e in enlaces if e.startswith("@")}
    nuevos = juristeca.novedades(hoy.year, conocidos)
    if hoy.month == 1:
        nuevos += juristeca.novedades(hoy.year - 1, conocidos)
    principales, tocados = [], {}
    for x in nuevos:
        f, g = juristeca.fila(x), juristeca.grupo(x)
        if not f:
            continue
        if g:
            mes = f[2][:7]
            if (g, mes) not in grupos:
                viejo = datos / "juristeca" / f"{g}-{mes}.json"
                grupos[g, mes] = {y[7]: y for y in json.loads(viejo.read_text(encoding="utf-8"))["filas"]} if viejo.exists() else {}
            grupos[g, mes][f[7]] = f
            tocados[g, mes] = grupos[g, mes]
        elif x[4] != juristeca.TC:
            principales.append(f)
    if tocados:
        juristeca.guardar_grupos(datos / "juristeca", tocados)
    if anadir_nuevas(archivo, principales):
        leidos = json.loads((datos / "archivo/indice.json").read_text(encoding="utf-8"))["boletines"]
        escribir_indice(datos / "archivo", guardar_archivo(datos / "archivo", archivo.values()), leidos)
    marca.write_text(str(hoy))
    print(f"Juristeca: {len(nuevos)} decisiones nuevas.")


def escribir_indice(carpeta, anos, boletines):
    (carpeta / "indice.json").write_text(json.dumps({"anos": anos, "boletines": sorted(boletines)}, ensure_ascii=False, indent=0), encoding="utf-8", newline="\n")
