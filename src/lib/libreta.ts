/** Lo que cada persona guarda en su propio teléfono o PC. No se envía a ningún sitio. */
export interface Fecha {
  tipo: string;
  /** Día y hora locales: 2027-01-15T09:00:00.000 */
  cuando: string;
  nota: string;
}
export type Clase = 'sentencia' | 'criterio' | 'norma';
/** Una decisión o norma guardada en un expediente. Se copia entera: sigue ahí aunque cambien los datos del sitio. */
export interface Pieza {
  clase: Clase;
  titulo: string;
  url: string;
  /** Tribunal y fecha, para reconocerla en la lista. */
  dato: string;
  /** Lista para pegar en un escrito, sin el enlace. */
  cita: string;
  nota: string;
}
export interface Expediente {
  id: string;
  nombre: string;
  nota: string;
  piezas: Pieza[];
}
export interface Libreta {
  fechas: Fecha[];
  /** Texto seguido → cuántos resultados había la última vez que se miró. */
  alertas: [string, number][];
  expedientes: Expediente[];
}

/* eslint-disable @typescript-eslint/no-explicit-any */
const CLASES: Clase[] = ['sentencia', 'criterio', 'norma'];
const texto = (x: unknown) => (typeof x === 'string' ? x : '');
const lista = (x: unknown): any[] => (Array.isArray(x) ? x.filter((y) => y && typeof y === 'object') : []);
/** Solo deja pasar lo que tiene la forma esperada: una copia puede venir de cualquier archivo. */
const limpiar = {
  fechas: (xs: unknown): Fecha[] =>
    lista(xs)
      .map((x) => ({ tipo: texto(x.tipo), cuando: texto(x.cuando), nota: texto(x.nota) }))
      .filter((x) => /^\d{4}-\d\d-\d\dT\d\d:\d\d/.test(x.cuando) && !Number.isNaN(Date.parse(x.cuando))),
  alertas: (xs: unknown) => lista(xs).filter((x) => typeof x[0] === 'string' && typeof x[1] === 'number').map((x) => [x[0], x[1]] as [string, number]),
  expedientes: (xs: unknown): Expediente[] =>
    lista(xs)
      .filter((x) => texto(x.id) && texto(x.nombre))
      .map((x) => ({
        id: x.id,
        nombre: x.nombre,
        nota: texto(x.nota),
        piezas: lista(x.piezas)
          .filter((p) => CLASES.includes(p.clase) && texto(p.titulo) && /^https?:\/\//.test(texto(p.url)))
          .map((p) => ({ clase: p.clase, titulo: p.titulo, url: p.url, dato: texto(p.dato), cita: texto(p.cita), nota: texto(p.nota) })),
      })),
};

// Mismas claves y formato que usó la primera versión del sitio: así nadie pierde lo que ya tenía anotado.
const clave = (x: string) => `flutter.${x}`;
function leer(almacen: Storage, x: string): unknown[] {
  try {
    const lista = JSON.parse(JSON.parse(almacen.getItem(clave(x)) ?? '"[]"'));
    return Array.isArray(lista) ? lista : [];
  } catch {
    return [];
  }
}

export const abrirLibreta = (almacen: Storage): Libreta => ({
  fechas: (leer(almacen, 'fechas') as [string, string, string][]).map(([tipo, cuando, nota]) => ({ tipo, cuando, nota })),
  alertas: leer(almacen, 'alertas') as [string, number][],
  expedientes: limpiar.expedientes(leer(almacen, 'expedientes')),
});

export function guardarLibreta(almacen: Storage, l: Libreta) {
  l.fechas.sort((a, b) => a.cuando.localeCompare(b.cuando));
  const poner = (x: string, valor: unknown) => almacen.setItem(clave(x), JSON.stringify(JSON.stringify(valor)));
  poner('fechas', l.fechas.map((f) => [f.tipo, f.cuando, f.nota]));
  poner('alertas', l.alertas);
  poner('expedientes', l.expedientes);
}

export const claveDe = (p: { url: string; titulo: string }) => `${p.url} ${p.titulo}`;

/* Copia de seguridad */
const MARCA = 'monitor-judicial-rd';
export const hacerCopia = (l: Libreta, ahora = new Date()) =>
  JSON.stringify({ app: MARCA, version: 1, hecha: ahora.toISOString(), fechas: l.fechas, alertas: l.alertas, expedientes: l.expedientes }, null, 1);

/** Devuelve nulo si el archivo no es una copia de este sitio. */
export function leerCopia(contenido: string): Libreta | null {
  try {
    const j = JSON.parse(contenido);
    if (j?.app !== MARCA) return null;
    return { fechas: limpiar.fechas(j.fechas), alertas: limpiar.alertas(j.alertas), expedientes: limpiar.expedientes(j.expedientes) };
  } catch {
    return null;
  }
}

/** Si las dos notas dicen cosas distintas se conservan ambas: nunca se pierde lo escrito. */
const juntarNotas = (a: string, b: string) => (a.includes(b) ? a : b.includes(a) ? b : `${a}\n\n${b}`);

/** Suma la copia a lo que ya hay, sin borrar ni repetir nada. */
export function sumarCopia(aqui: Libreta, copia: Libreta): Libreta {
  const fecha = (f: Fecha) => `${f.tipo} ${f.cuando} ${f.nota}`;
  const fechas = new Map([...aqui.fechas, ...copia.fechas].map((f) => [fecha(f), f]));
  const alertas = new Map([...copia.alertas, ...aqui.alertas]);
  const expedientes = new Map(aqui.expedientes.map((e) => [e.id, e]));
  for (const e of copia.expedientes) {
    const mio = expedientes.get(e.id);
    const piezas = new Map(mio?.piezas.map((p) => [claveDe(p), p]));
    for (const p of e.piezas) {
      const mia = piezas.get(claveDe(p));
      piezas.set(claveDe(p), mia ? { ...mia, nota: juntarNotas(mia.nota, p.nota) } : p);
    }
    expedientes.set(e.id, { id: e.id, nombre: mio?.nombre ?? e.nombre, nota: juntarNotas(mio?.nota ?? '', e.nota), piezas: [...piezas.values()] });
  }
  return { fechas: [...fechas.values()].sort((a, b) => a.cuando.localeCompare(b.cuando)), alertas: [...alertas], expedientes: [...expedientes.values()] };
}

/* Calendario */
/** La hora anotada es la dominicana (UTC-4 todo el año); al calendario va en UTC para que no dependa del equipo. */
const enUtc = (cuando: string, masHoras = 0) =>
  new Date(Date.parse(`${cuando.slice(0, 16)}:00Z`) + (4 + masHoras) * 3_600_000).toISOString().replace(/[-:]|\.\d{3}/g, '');
const asunto = (f: Fecha) => `${f.tipo}: ${f.nota}`;

/** El formato pide líneas de 75 bytes como máximo. */
function doblar(linea: string) {
  let salida = '', bytes = 0;
  for (const c of linea) {
    const n = new TextEncoder().encode(c).length;
    if (bytes + n > 73) {
      salida += '\r\n ';
      bytes = 1;
    }
    salida += c;
    bytes += n;
  }
  return salida;
}

/** Archivo de calendario (.ics) con aviso un día y una hora antes. */
export function paraCalendario(f: Fecha, ahora = new Date()) {
  const seguro = (t: string) => t.replace(/[\\;,]/g, '\\$&').replace(/\r?\n/g, '\\n');
  const aviso = (antes: string) => ['BEGIN:VALARM', 'ACTION:DISPLAY', `DESCRIPTION:${seguro(asunto(f))}`, `TRIGGER:-${antes}`, 'END:VALARM'];
  let huella = 5381;
  for (const c of `${f.tipo}${f.cuando}${f.nota}`) huella = ((huella * 33) ^ c.codePointAt(0)!) >>> 0;
  return [
    'BEGIN:VCALENDAR', 'VERSION:2.0', `PRODID:-//${MARCA}//ES`, 'METHOD:PUBLISH', 'BEGIN:VEVENT',
    `UID:${enUtc(f.cuando)}-${huella.toString(36)}@${MARCA}`,
    `DTSTAMP:${ahora.toISOString().replace(/[-:]|\.\d{3}/g, '')}`,
    `DTSTART:${enUtc(f.cuando)}`, `DTEND:${enUtc(f.cuando, 1)}`, `SUMMARY:${seguro(asunto(f))}`,
    ...aviso('P1D'), ...aviso('PT1H'), 'END:VEVENT', 'END:VCALENDAR', '',
  ].map(doblar).join('\r\n');
}
export const enGoogle = (f: Fecha) =>
  `https://calendar.google.com/calendar/render?${new URLSearchParams({ action: 'TEMPLATE', text: asunto(f), dates: `${enUtc(f.cuando)}/${enUtc(f.cuando, 1)}` })}`;

export function falta(cuando: string, ahora = new Date()): string {
  const d = new Date(cuando);
  const dia = (x: Date) => Date.UTC(x.getFullYear(), x.getMonth(), x.getDate());
  const n = (dia(d) - dia(ahora)) / 86_400_000;
  if (n === 0) return 'Hoy';
  if (n === 1) return 'Mañana';
  if (n > 1) return `Faltan ${n} días`;
  return n === -1 ? 'Fue ayer' : `Pasó hace ${-n} días`;
}
