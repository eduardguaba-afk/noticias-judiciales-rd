"""Decisiones de la Juristeca (base oficial de la Escuela Nacional de la Judicatura), a partir de los datos de su ficha.

Cada registro: [id, título, fecha, materias, tribunal, sala, ponente, fallo, proceso, número, expediente, distrito].
Los juzgados y cortes van por grupos (materia o tribunal, y año) en web/datos/juristeca/; la app carga solo los que se piden.
"""
import hashlib
import json
import re
import time
import urllib.request
from collections import Counter, defaultdict

SCJ, TSA, TC = "Suprema Corte de Justicia", "Tribunal Superior Administrativo", "Tribunal Constitucional"
AMBITO = {"Penal": "Penal", "Tránsito": "Penal", "Laboral": "Laboral", "Inmobiliaria": "Tierras", "Inmobiliario": "Tierras", "Tierras": "Tierras",
          "Contencioso-administrativo": "Administrativo y tributario", "Contencioso-tributario": "Administrativo y tributario",
          "Civil": "Civil y comercial", "Comercial": "Civil y comercial", "Familia": "Familia", "Disciplinaria": "Disciplinario"}


def limpio(t):
    return re.sub(r"\s+", " ", t or "").strip(" .|")


def fila(x):
    ident, _titulo, fecha, materias, tribunal, sala, juez, fallo, proceso, numero, expediente, _distrito = x
    m = re.fullmatch(r"(\d\d)/(\d\d)/((?:19|20)\d\d)", fecha or "")
    numero, tribunal, sala = limpio(numero), limpio(tribunal), limpio(sala)
    if not m or not numero or not tribunal:
        return None
    if tribunal in (SCJ, TSA):
        medio = {SCJ: "SCJ", TSA: "TSA"}[tribunal] + (f", {sala}" if sala and sala != tribunal else "")
    else:
        medio = sala if len(sala) > 25 else tribunal
    ambito = next((AMBITO[a] for a in materias or [] if a in AMBITO), "Otros")
    detalle = ". ".join(t for t in (limpio(proceso), limpio(fallo), f"Juez: {limpio(juez)}" if limpio(juez) else "",
                                    f"Exp. {limpio(expediente)}" if limpio(expediente) else "") if t)
    return [medio, numero, f"{m[3]}-{m[2]}-{m[1]}", ambito, "", "", detalle, f"@{ident}"]


def fallos(registros, minimo=30):
    """Cuántas veces decidió en cada sentido cada sala y cada juez; con menos de `minimo` decisiones no se muestra."""
    salas, jueces = defaultdict(Counter), defaultdict(Counter)
    for x in registros:
        fallo, materia = limpio(x[7]).capitalize(), limpio((x[3] or ["Otros"])[0])
        tribunal, sala, juez = limpio(x[4]), limpio(x[5]), limpio(x[6])
        if not fallo or not tribunal:
            continue
        lugar = f"{tribunal}, {sala}" if sala and len(sala) <= 25 and sala != tribunal else sala or tribunal
        salas[lugar, materia][fallo] += 1
        # Un campo con varios nombres es un tribunal colegiado: no se le atribuye a una sola persona.
        if juez and not re.search(r"[,;/]| y ", juez):
            jueces[juez, materia][fallo] += 1

    def lista(d):
        r = []
        for (quien, materia), c in d.items():
            total = sum(c.values())
            if total >= minimo:
                top = dict(c.most_common(5))
                if total > sum(top.values()):
                    top["Otros resultados"] = total - sum(top.values())
                r.append([quien, materia, total, top])
        return sorted(r, key=lambda f: (-f[2], f[0]))

    return {"salas": lista(salas), "jueces": lista(jueces)}


GRUPOS = {"penal": "Penal", "cortes": "Cortes de apelación y Tierras"}


def grupo(x):
    """A qué grupo va una decisión de juzgado o corte; la Suprema Corte, el TSA y el TC van al archivo principal."""
    if x[4] in (SCJ, TSA, TC):
        return None
    if "Penal" in (x[3] or []) and not re.search(r"(?i)corte de apelaci|corte de trabajo", x[4] or ""):
        return "penal"
    return "cortes" if re.search(r"(?i)^cortes?\b|corte de (apelaci|trabajo)|^tribunal superior de tierras", x[4] or "") else None


def guardar_grupos(carpeta, filas):
    """`filas`: {(grupo, "AAAA-MM"): {enlace: fila}}. Un archivo por mes; reescribe solo esos meses y rehace el índice."""
    carpeta.mkdir(parents=True, exist_ok=True)
    for (g, mes), d in filas.items():
        orden = sorted(d.values(), key=lambda f: (f[2], f[0], f[1], f[7]), reverse=True)
        t = json.dumps({"filas": orden}, ensure_ascii=False, separators=(",", ":")).replace("],[", "],\n[")
        (carpeta / f"{g}-{mes}.json").write_text(t, encoding="utf-8", newline="\n")
    grupos = {}
    for a in sorted(carpeta.glob("*-*-*.json"), reverse=True):
        g, ano, _ = a.stem.split("-")
        t = a.read_bytes()
        grupos.setdefault((ano, g), []).append([a.stem, len(json.loads(t)["filas"]), hashlib.sha256(t).hexdigest()[:10]])
    orden = sorted(grupos, key=lambda k: (-int(k[0]), list(GRUPOS).index(k[1])))
    indice = [[f"{g}-{ano}", f"{GRUPOS[g]} {ano}", grupos[ano, g]] for ano, g in orden]
    (carpeta / "indice.json").write_text(json.dumps({"grupos": indice}, ensure_ascii=False, indent=0), encoding="utf-8", newline="\n")


# ---------------------------------------------------------------- Consulta

BASE = "https://juristeca.edu.do/base/domenj/jurisprudencia/searches"
ANO, MATERIA, CLASE, ORIGEN = "anyo_latam_ifacet", "ambitos_latam_sfacet", "clase_latam_sfacet", "origen_latam_sfacet"
CONSULTAS = [(CLASE, SCJ), (ORIGEN, TSA), (MATERIA, "Penal"), (CLASE, "Corte de Apelación y equivalentes")]


class Consulta:
    def __init__(self):
        self.red = urllib.request.build_opener(urllib.request.HTTPCookieProcessor())
        self.red.addheaders = [("User-Agent", "Mozilla/5.0 (compatible; RSSReader/1.0)")]
        with self.red.open(BASE, timeout=60) as r:
            self.ficha = re.search(r"token_id=([0-9a-f]+)", r.geturl())[1]

    def pagina(self, filtros, n, filas=100):
        d = {"search_tokens": [], "sub_searches": [], "query_field": "all", "query_format": "substring", "group_type": "", "rows": filas, "page": n,
             "filters": [{"name": a, "values": [b], "operator": "OR", "sign": "POSITIVE"} for a, b in filtros], "sort": "fecha desc",
             "config": {"hide_empty_values": False, "related_search": None, "related_token": None}, "empty_facets": True, "related_search": "", "related_token": ""}
        q = urllib.request.Request(f"{BASE}/{self.ficha}", json.dumps(d).encode(), {"Content-Type": "application/json", "Accept": "application/json"}, method="PUT")
        with self.red.open(q, timeout=90) as r:
            return [registro(x) for x in json.loads(r.read())["result"]]


def registro(x):
    d = x["descriptores"]
    return [x["id"], x["title"]] + [d.get(k) for k in ("fecha", "ambitos", "origen", "instancia", "ponente", "sentidoDelFallo", "tipoproceso", "numero", "numeroexpediente", "distrito")]


def novedades(ano, conocidos, paginas=8, pausa=1.5):
    """Lo más reciente de cada consulta, hasta llegar a una página que ya se tiene entera."""
    c, r = Consulta(), {}
    for filtro in CONSULTAS:
        for n in range(paginas):
            pag = c.pagina([(ANO, str(ano)), filtro], n)
            nuevas = [x for x in pag if x[0] not in conocidos]
            r.update((x[0], x) for x in nuevas)
            time.sleep(pausa)
            if not nuevas:
                break
    return list(r.values())
