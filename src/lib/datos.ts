export type Tipo = 'sentencia' | 'jurisprudencia' | 'noticia';

/** Una sentencia, un criterio jurisprudencial o una noticia. */
export interface Ficha {
  tipo: Tipo;
  titulo: string;
  url: string;
  medio: string;
  tema: string;
  detalle: string;
  resumen: string;
  criterio: string;
  referencia: string;
  imagen: string;
  recurrente: string;
  recurrido: string;
  /** Falso cuando el documento solo dice el mes. */
  conDia: boolean;
  policial: boolean;
  /** De las noticias: si vienen del monitor judicial y si mencionan al director de la Policía. */
  judicial: boolean;
  sobreDirector: boolean;
  /** Milisegundos, ya en hora dominicana: se leen siempre con las funciones UTC. */
  publicada: number;
  busqueda?: string;
}

export interface Director {
  nombre: string;
  rango: string;
  desde: string;
  decreto: string;
}

/* eslint-disable @typescript-eslint/no-explicit-any */
type Json = Record<string, any>;

export const DIA = 86_400_000;
const CUATRO_HORAS = 4 * 3_600_000;
export const horaRD = (iso: string) => Date.parse(iso) - CUATRO_HORAS;
export const diaDe = (ms: number) => Math.floor(ms / DIA) * DIA;
export const hoyRD = () => diaDe(Date.now() - CUATRO_HORAS);

const SIN_TILDE: Record<string, string> = { á: 'a', é: 'e', í: 'i', ó: 'o', ú: 'u', ü: 'u', ñ: 'n', à: 'a', è: 'e', ì: 'i', ò: 'o', ù: 'u' }; // las graves son erratas de algunos documentos

/** Minúsculas y sin tildes, con el mismo largo que el original. */
export const sinTildes = (t: string) => t.toLowerCase().replace(/[áéíóúüñàèìòù]/g, (c) => SIN_TILDE[c]);

export const palabrasDe = (t: string) => sinTildes(t).split(/[\s,;]+/).filter(Boolean);

export function deJson(j: Json): Ficha {
  const sentencia = j.tipo === 'sentencia';
  return {
    tipo: j.tipo,
    titulo: j.titulo,
    url: j.url,
    medio: j.medio,
    // En las sentencias se filtra por ámbito; el tipo de proceso va aparte.
    tema: sentencia ? 'Constitucional' : j.tema,
    detalle: sentencia ? j.tema : '',
    resumen: j.resumen ?? '',
    criterio: j.criterio ?? '',
    referencia: j.referencia ?? '',
    imagen: j.imagen ?? '',
    recurrente: '',
    recurrido: '',
    conDia: true,
    policial: j.policial ?? false,
    judicial: j.judicial ?? true,
    sobreDirector: j.sobre_director ?? false,
    publicada: horaRD(j.publicada),
  };
}

export type Fila = [string, string, string, string, string, string, string, string];
const POLICIA = /\bpolici(a|as|al|ales)\b/;

/** Una fila del archivo: [tribunal, número, fecha, ámbito, recurrente, recurrido, detalle, enlace]. */
export function deArchivo([medio, numero, fecha, tema, recurrente, recurrido, detalle, enlace]: Fila, urls: string[]): Ficha {
  const corte = enlace.indexOf('#');
  const [a, m, d] = fecha.split('-').map(Number);
  return {
    tipo: 'sentencia',
    medio,
    titulo: `${numero.includes('SRES') ? 'Resolución' : 'Sentencia'} ${/^\d+$/.test(numero) ? 'núm. ' : ''}${numero}`,
    // «3#1417» es la página 1417 del tercer documento de la lista; «@123», una ficha de la Juristeca.
    url: enlace.startsWith('@')
      ? `https://juristeca.edu.do/base/domenj/documents/${enlace.slice(1)}`
      : corte > 0
        ? `${urls[+enlace.slice(0, corte)]}#page=${enlace.slice(corte + 1)}`
        : enlace,
    tema,
    detalle,
    recurrente,
    recurrido,
    resumen: medio === 'Tribunal Constitucional' ? recurrente : '',
    criterio: '',
    referencia: '',
    imagen: '',
    conDia: d !== undefined,
    policial: POLICIA.test(sinTildes(`${recurrente} ${recurrido}`).replaceAll('interior y policia', '')),
    judicial: true,
    sobreDirector: false,
    publicada: Date.UTC(a, m - 1, d ?? 1),
  };
}

/** Junta las noticias policiales con las judiciales. Cada enlace sale una sola vez, aunque esté en las dos listas o repetido en una. */
export function unir(judiciales: Json[], policiales: Json[]): Json[] {
  const porUrl = new Map(policiales.toReversed().map((p) => [p.url, p]));
  const vistas = new Set<string>();
  const primeras = judiciales.flatMap((j) => {
    if (j.tipo !== 'noticia') return [j];
    if (vistas.has(j.url)) return []; // el medio cambió el titular: queda el más nuevo
    vistas.add(j.url);
    const p = porUrl.get(j.url);
    if (!p) return [j];
    porUrl.delete(j.url);
    return [{ ...j, policial: true, sobre_director: p.sobre_director }];
  });
  return [...primeras, ...[...porUrl.values()].reverse().map((p) => ({ ...p, tipo: 'noticia', policial: true, judicial: false }))];
}

const textoDe = (f: Ficha) =>
  (f.busqueda ??= sinTildes(
    `${f.titulo} ${f.medio} ${f.referencia} ${f.tema} ${f.detalle} ${f.resumen} ${f.criterio} ${f.recurrente} ${f.recurrido}`,
  ));

export interface Filtros {
  texto?: string;
  tema?: string;
  medio?: string;
  dias?: number;
  ano?: number;
  hoy?: number;
}

export function filtrar(todas: Ficha[], { texto = '', tema, medio, dias, ano, hoy = hoyRD() }: Filtros): Ficha[] {
  const palabras = palabrasDe(texto);
  const desde = dias ? hoy - (dias - 1) * DIA : ano ? Date.UTC(ano, 0, 1) : -Infinity;
  const hasta = ano ? Date.UTC(ano + 1, 0, 1) : Infinity;
  return todas.filter(
    (f) =>
      (!tema || f.tema === tema) &&
      (!medio || f.medio === medio) &&
      f.publicada >= desde &&
      f.publicada < hasta &&
      palabras.every((p) => textoDe(f).includes(p)),
  );
}

const literal = (p: string) => p.replace(/[.*+?^${}()|[\]\\]/g, '\\$&');

/**
 * Los tramos [inicio, fin) de `texto` que coinciden con lo buscado, sin importar tildes ni mayúsculas.
 * Si aparece la frase completa se marca entera; si no, cada palabra desde su comienzo.
 */
export function coincidencias(texto: string, buscado: string): [number, number][] {
  const palabras = palabrasDe(buscado);
  const t = sinTildes(texto);
  if (!palabras.length || t.length !== texto.length) return [];
  const buscar = (patron: string) =>
    [...t.matchAll(new RegExp(patron, 'g'))].map((m): [number, number] => [m.index, m.index + m[0].length]);
  const patron = palabras.map(literal).join('[\\s,;.]+');
  const frase = buscar(`(?<![a-z0-9])${patron}`);
  if (frase.length) return frase;
  const sueltas = palabras
    .filter((p) => p.length > 2 || palabras.length === 1)
    .map(literal)
    .sort((a, b) => b.length - a.length);
  const comienzos = sueltas.length ? buscar(`(?<![a-z0-9])(?:${sueltas.join('|')})`) : [];
  // Si solo aparece dentro de otra palabra, se marca ahí: es lo que hizo salir el resultado.
  return comienzos.length ? comienzos : buscar(patron);
}

/** Cuenta repeticiones, de mayor a menor. */
export function conteo(xs: Iterable<string>): [string, number][] {
  const m = new Map<string, number>();
  for (const x of xs) m.set(x, (m.get(x) ?? 0) + 1);
  return [...m].sort((a, b) => b[1] - a[1]);
}

/** Si lo escrito en la portada pide una ley y no una sentencia. */
export const pideLey = (t: string) =>
  /^(ley|leyes|codigo|constitucion|decreto|reglamento)\b|^\d{1,4}-\d{2}$/.test(sinTildes(t.trim()));

/** Dirección para abrir la versión publicada si es más nueva que esta, o null. */
export function direccionNueva(actual: string, propia: string, publicada: string): string | null {
  const u = new URL(actual);
  if (!propia || !publicada || publicada === propia || u.searchParams.get('v') === publicada) return null;
  u.searchParams.set('v', publicada);
  return u.toString();
}
