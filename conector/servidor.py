"""Conector (MCP) del Monitor judicial RD para la app de Claude. Solo usa la biblioteca estándar de Python.

Busca en las fichas del archivo publicado y devuelve número y enlace oficial; no lee el texto de las sentencias.
Las consultas se resuelven en este equipo: al sitio solo se le piden los archivos de datos.
"""
import gzip
import hashlib
import json
import re
import sys
import time
import unicodedata
import urllib.request
from collections import Counter
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

SITIO = "https://eduardguaba-afk.github.io/noticias-judiciales-rd/datos/"
LOCAL = Path(__file__).resolve().parent.parent / "web" / "datos"
GUARDADO = Path.home() / ".monitor-judicial"
JURISTECA = "https://juristeca.edu.do/base/domenj/documents/"
VIGENCIA = 3 * 3600
AVISO = ("Son datos de la ficha de cada decisión, no su texto. No afirmes qué razonó el tribunal ni cites pasajes a partir de esto: "
         "da el número y el enlace para que la persona abra la sentencia y lo confirme.")
VACIAS = set("a al con contra de del e el en la las lo los o para por que se sobre su un una vs y".split())


def llano(t):
    t = "".join(c for c in unicodedata.normalize("NFD", t.lower()) if unicodedata.category(c) != "Mn")
    return " " + re.sub(r"[^a-z0-9]+", " ", t).strip()


def terminos(consulta):
    """Cada palabra se busca al inicio de palabra; un número con guiones se busca entero."""
    t = [llano(p) for p in consulta.split()]
    return [p for p in dict.fromkeys(t) if p.strip() and p.strip() not in VACIAS]


# ---------------------------------------------------------------- Datos

def bajar(ruta):
    q = urllib.request.Request(SITIO + ruta, headers={"User-Agent": "monitor-judicial", "Accept-Encoding": "gzip"})
    with urllib.request.urlopen(q, timeout=40) as r:
        b = r.read()
        return gzip.decompress(b) if r.headers.get("Content-Encoding") == "gzip" else b


def leer(ruta, huella=None):
    """El archivo pedido: la copia guardada si sigue al día; si no, del sitio. Sin internet sirve lo último que haya."""
    copia, local = GUARDADO / ruta, LOCAL / ruta
    if huella:
        for p in (copia, local):
            if p.exists() and hashlib.sha256(b := p.read_bytes().replace(b"\r\n", b"\n")).hexdigest()[:10] == huella:
                return json.loads(b)
    elif copia.exists() and time.time() - copia.stat().st_mtime < VIGENCIA:
        return json.loads(copia.read_bytes())
    try:
        b = bajar(ruta)
        j = json.loads(b)
        copia.parent.mkdir(parents=True, exist_ok=True)
        copia.write_bytes(b)
        return j
    except Exception as e:
        print(f"{ruta}: {type(e).__name__} {e}", file=sys.stderr)
        for p in (copia, local):
            if p.exists():
                return json.loads(p.read_bytes())
        raise RuntimeError("No se pudieron leer los datos: revisa la conexión a internet.") from e


_filas = {}  # (archivo, huella) -> [(texto para buscar, fila)] del archivo principal


def del_ano(ruta, huella, conservar):
    if (ruta, huella) in _filas:
        return _filas[ruta, huella]
    j = leer(ruta, huella)
    r = []
    for f in j["filas"]:
        if m := re.match(r"(\d+)#(\d+)$", f[7]):
            f = f[:7] + [f"{j['urls'][int(m[1])]}#page={m[2]}"]
        elif f[7].startswith("@"):
            f = f[:7] + [JURISTECA + f[7][1:]]
        r.append((llano(" ".join(f[:2] + f[3:7])), f))
    if conservar:
        _filas[ruta, huella] = r
    return r


def constitucionales():
    """Las del Tribunal Constitucional que aún no han pasado al archivo por año."""
    for n in leer("noticias.json")["noticias"]:
        if n["tipo"] == "sentencia":
            f = [n["medio"], n["titulo"].replace("Sentencia ", ""), n["publicada"][:10], "Constitucional", "", "", n["resumen"], n["url"]]
            yield llano(" ".join(f[:2] + f[3:7])), f


# ---------------------------------------------------------------- Herramientas

def buscar_sentencias(consulta="", tribunal="", ambito="", ano_desde=1994, ano_hasta=2100, incluir_juzgados=False, limite=15):
    ts = terminos(consulta)
    # Siglas: en las fichas el tribunal aparece como «SCJ, Segunda Sala» o «TSA, Primera Sala».
    lugar = llano(tribunal).replace(" suprema corte de justicia", " scj").replace(" suprema corte", " scj")
    lugar = lugar.replace(" tribunal superior administrativo", " tsa").replace(" tc", " tribunal constitucional").split()
    lugar = [" " + p for p in lugar if p not in VACIAS]
    if not ts and not lugar and not ambito:
        raise ValueError("Indica qué buscar: un nombre, un número, un tema o un tribunal.")
    archivos = [("archivo/%s.json" % a, h, True) for a, _, h in leer("archivo/indice.json")["anos"] if ano_desde <= a <= ano_hasta]
    if incluir_juzgados:
        archivos += [(f"juristeca/{c}.json", h, False) for _, _, meses in leer("juristeca/indice.json")["grupos"]
                     for c, _, h in meses if ano_desde <= int(c.split("-")[1]) <= ano_hasta]
    halladas, sueltas, vistas = [], Counter(), set()

    def mirar(filas):
        for texto, f in filas:
            if (lugar and not all(p in llano(f[0]) for p in lugar)) or (ambito and llano(ambito) not in llano(f[3])):
                continue
            hay = [t for t in ts if t in texto]
            sueltas.update(hay)
            if len(hay) == len(ts) and (f[0], f[1], f[7]) not in vistas:
                vistas.add((f[0], f[1], f[7]))
                halladas.append(f)

    mirar(x for x in constitucionales() if ano_desde <= int(x[1][2][:4]) <= ano_hasta)
    with ThreadPoolExecutor(4) as e:
        for filas in e.map(lambda a: del_ano(*a), archivos):
            mirar(filas)
    halladas.sort(key=lambda f: f[2], reverse=True)
    r = {"aviso": AVISO, "total": len(halladas), "mostradas": min(limite, len(halladas)),
         "por_tribunal": dict(Counter(f[0].split(",")[0] for f in halladas).most_common(8)),
         "por_ano": dict(sorted(Counter(f[2][:4] for f in halladas).items(), reverse=True)),
         "sentencias": [ficha(f) for f in halladas[:limite]]}
    if not halladas and len(ts) > 1:
        r["sugerencia"] = "Ninguna ficha tiene todas las palabras. Fichas con cada una por separado: " + ", ".join(
            f"«{t.strip()}» {sueltas[t]}" for t in ts)
    if not incluir_juzgados:
        r["nota"] = "No se miraron juzgados ni cortes de apelación; para incluirlos usa incluir_juzgados (allí los nombres están ocultos)."
    return r


def ficha(f):
    medio, numero, fecha, ambito, recurrente, recurrido, detalle, enlace = f
    r = {"numero": numero, "tribunal": medio, "fecha": fecha, "ambito": ambito}
    if recurrente or recurrido:
        r |= {"recurrente": recurrente, "recurrido": recurrido}
    elif enlace.startswith(JURISTECA):
        r["partes"] = "la ficha oficial no las muestra"
    if detalle:
        r["detalle"] = detalle
    r["enlace"] = enlace
    if enlace.rstrip("/") == "https://consultatsa.poderjudicial.gob.do":
        r["como_abrir"] = "el enlace es el buscador del tribunal: escribe allí el número"
    return r


def buscar_leyes(consulta, limite=15):
    ts = terminos(consulta)
    j = leer("leyes.json")
    h = [x[:3] for x in j.get("policia", []) + j["leyes"] if all(t in llano(x[0]) for t in ts)]
    return {"aviso": "Es el título y el enlace; abre la norma para leer sus artículos y comprobar si fue modificada.", "total": len(h),
            "leyes": [{"titulo": t, "ano": a, "enlace": u} for t, a, u in h[:limite]]}


def como_fallan(consulta, tipo="salas", limite=10):
    j, ts = leer("fallos.json"), terminos(consulta)
    h = [x for x in j[tipo] if all(t in llano(f"{x[0]} {x[1]}") for t in ts)]
    return {"aviso": j["nota"] + " Son conteos de decisiones publicadas: no predicen un caso.", "total": len(h),
            "resultados": [{"nombre": n, "materia": m, "decisiones": k, "sentido": s} for n, m, k, s in h[:limite]]}


def buscar_criterios(consulta, limite=8):
    ts = terminos(consulta)
    h = [n for n in leer("noticias.json")["noticias"] if n["tipo"] == "jurisprudencia"
         and all(t in llano(f"{n['titulo']} {n['tema']} {n['criterio']}") for t in ts)]
    return {"aviso": "Criterios de «Principales Decisiones» de la Suprema Corte, desde 2025. El enlace abre el PDF en su página.", "total": len(h),
            "criterios": [{"titulo": n["titulo"], "sala": n["medio"], "sentencia": n.get("referencia", ""), "criterio": n["criterio"],
                           "enlace": n["url"]} for n in h[:limite]]}


def _esquema(obligatorios=(), **p):
    return {"type": "object", "properties": p, "required": list(obligatorios), "additionalProperties": False}


_texto = lambda d: {"type": "string", "description": d}
_limite = lambda d, m: {"type": "integer", "description": "Cuántos devolver.", "default": d, "minimum": 1, "maximum": m}
HERRAMIENTAS = {
    "buscar_sentencias": (buscar_sentencias, "Busca sentencias de República Dominicana (Suprema Corte desde 1994, Tribunal Superior Administrativo, "
        "Tribunal Constitucional; juzgados y cortes de apelación si se pide) por nombre de una parte, número, expediente, juez, tipo de proceso o "
        "resultado. Mira solo la ficha, no el texto completo. Exige todas las palabras: usa pocas y prueba variantes (policía / policía nacional; "
        "desvinculación / amparo / cancelación).", _esquema(
        consulta=_texto("Palabras o número. Ej.: «policía nacional amparo», «SCJ-SS-25-0094»."),
        tribunal=_texto("Opcional. Ej.: SCJ, Segunda Sala; TSA; Tribunal Constitucional."),
        ambito=_texto("Opcional: Penal, Administrativo, Laboral, Civil, Tierras, Constitucional, Familia."),
        ano_desde={"type": "integer"}, ano_hasta={"type": "integer"},
        incluir_juzgados={"type": "boolean", "default": False, "description": "Añade juzgados penales y cortes de apelación desde 2024. Tarda más."},
        limite=_limite(15, 50))),
    "buscar_leyes": (buscar_leyes, "Busca leyes, códigos, constituciones y decretos y reglamentos de la Policía Nacional por número o tema; da título y enlace oficial.",
        _esquema(["consulta"], consulta=_texto("Ej.: «590-16», «código procesal penal»."), limite=_limite(15, 50))),
    "como_fallan": (como_fallan, "Cuántas veces cada sala o juez ponente acogió, rechazó, declaró inadmisible, etc.", _esquema(["consulta"],
        consulta=_texto("Nombre del juez, sala o materia. Ej.: «tercera sala laboral»."),
        tipo={"type": "string", "enum": ["salas", "jueces"], "default": "salas"}, limite=_limite(10, 40))),
    "buscar_criterios": (buscar_criterios, "Busca criterios jurisprudenciales publicados por la Suprema Corte, con su texto y la sentencia de origen.",
        _esquema(["consulta"], consulta=_texto("Tema. Ej.: «prescripción», «prueba ilícita»."), limite=_limite(8, 30))),
}


# ---------------------------------------------------------------- Protocolo

def atender(m):
    metodo, p = m.get("method"), m.get("params") or {}
    if metodo == "initialize":
        return {"protocolVersion": p.get("protocolVersion", "2025-06-18"), "capabilities": {"tools": {}},
                "serverInfo": {"name": "monitor-judicial-rd", "title": "Monitor judicial RD", "version": "1.0.0"},
                "instructions": "Fichas de sentencias y leyes dominicanas. Da siempre el número y el enlace que devuelve la herramienta, sin inventar "
                                "ninguno. " + AVISO}
    if metodo == "ping":
        return {}
    if metodo == "tools/list":
        return {"tools": [{"name": n, "description": d, "inputSchema": e, "annotations": {"readOnlyHint": True, "openWorldHint": False}}
                          for n, (_, d, e) in HERRAMIENTAS.items()]}
    if metodo == "tools/call":
        try:
            f, _, esquema = HERRAMIENTAS[p["name"]]
            a = {k: v for k, v in (p.get("arguments") or {}).items() if k in esquema["properties"] and v is not None}
            if "limite" in a:
                a["limite"] = max(1, min(int(a["limite"]), esquema["properties"]["limite"]["maximum"]))
            return {"content": [{"type": "text", "text": json.dumps(f(**a), ensure_ascii=False, indent=1)}]}
        except Exception as e:
            return {"content": [{"type": "text", "text": f"No se pudo buscar: {e}"}], "isError": True}
    raise LookupError(metodo)


def main():
    sys.stdin.reconfigure(encoding="utf-8")
    sys.stdout.reconfigure(encoding="utf-8", newline="\n")
    sys.stderr.reconfigure(encoding="utf-8")
    for linea in sys.stdin:
        if not linea.strip():
            continue
        m = json.loads(linea)
        if "id" not in m or "method" not in m:  # avisos, sin respuesta
            continue
        try:
            r = {"result": atender(m)}
        except LookupError:
            r = {"error": {"code": -32601, "message": "Método desconocido"}}
        print(json.dumps({"jsonrpc": "2.0", "id": m["id"], **r}, ensure_ascii=False), flush=True)


if __name__ == "__main__":
    main()
