import { type Director, type Fila, type Ficha, deArchivo, deJson, direccionNueva, horaRD, unir } from './datos';
import { type Expediente, type Pieza, abrirLibreta, claveDe, guardarLibreta } from './libreta';

declare const __VERSION__: string;

/* eslint-disable @typescript-eslint/no-explicit-any */
type Json = Record<string, any>;

/** `fijo`: el nombre ya lleva la huella del contenido y se puede reusar; si no, se pregunta al servidor si cambió. */
async function json(url: string, fijo = false): Promise<any> {
  const r = await fetch(url, { cache: fijo ? 'default' : 'no-cache', signal: AbortSignal.timeout(60_000) });
  if (!r.ok) throw new Error(`Respuesta ${r.status}`);
  return r.json();
}

/** Las noticias policiales las recoge su propio robot, que las publica aquí cada 40 minutos. */
const POLICIALES = 'https://eduardguaba-afk.github.io/noticias-policia-rd/datos/noticias.json';

type Fase = 'espera' | 'cargando' | 'listo' | 'fallo';

class Datos {
  fase = $state<Fase>('espera');
  fasePolicia = $state<Fase>('espera');
  actualizado = $state(0);
  director = $state.raw<Director | null>(null);
  #judicial = $state.raw<Json[]>([]);
  #policial = $state.raw<Json[]>([]);
  #fichas = $derived(unir(this.#judicial, this.#policial).map(deJson));
  sentencias = $derived(this.#fichas.filter((f) => f.tipo === 'sentencia'));
  criterios = $derived(this.#fichas.filter((f) => f.tipo === 'jurisprudencia'));
  noticias = $derived(this.#fichas.filter((f) => f.tipo === 'noticia'));

  async cargar() {
    if (this.fase !== 'listo') this.fase = 'cargando';
    try {
      const j = await json('datos/noticias.json');
      if (horaRD(j.actualizado) !== this.actualizado) {
        this.#judicial = j.noticias;
        this.actualizado = horaRD(j.actualizado);
      }
      this.fase = 'listo';
    } catch {
      if (this.fase !== 'listo') this.fase = 'fallo'; // si ya había datos, se conservan
    }
  }

  /** Solo se piden al entrar en una sección que las usa. */
  async cargarPolicia() {
    if (this.fasePolicia !== 'listo') this.fasePolicia = 'cargando';
    try {
      const j = await json(POLICIALES);
      this.#policial = j.noticias;
      this.director = j.director;
      this.fasePolicia = 'listo';
    } catch {
      if (this.fasePolicia !== 'listo') this.fasePolicia = 'fallo';
    }
  }

  /** Trae lo nuevo sin borrar la pantalla ni los filtros. */
  renovar() {
    void this.cargar();
    if (this.fasePolicia !== 'espera') void this.cargarPolicia();
    void versionNueva();
  }
}
export const datos = new Datos();

/** Archivo histórico de sentencias: un archivo por año, del más nuevo al más viejo. */
class Archivo {
  anos = $state.raw<[number, number, string][]>([]);
  fichas = $state.raw<Ficha[]>([]);
  leidos = $state(0);
  fallo = $state(false);
  #trabajando = false;
  total = $derived(this.anos.reduce((s, a) => s + a[1], 0));
  completo = $derived(this.anos.length > 0 && this.leidos === this.anos.length);
  siguiente = $derived(this.anos[this.leidos]?.[0]);

  async indice() {
    if (!this.anos.length) this.anos = (await json('datos/archivo/indice.json')).anos;
  }
  async cargar() {
    if (this.#trabajando || this.completo) return;
    this.#trabajando = true;
    this.fallo = false;
    try {
      await this.indice();
      while (!this.completo) {
        const tanda = this.anos.slice(this.leidos, this.leidos + 4);
        const partes = await Promise.all(tanda.map(([ano, , huella]) => json(`datos/archivo/${ano}.json?v=${huella}`, true)));
        const nuevas = partes.flatMap((p: { filas: Fila[]; urls: string[] }) => p.filas.map((x) => deArchivo(x, p.urls)));
        this.fichas = this.fichas.concat(nuevas);
        this.leidos += tanda.length;
        await new Promise((r) => setTimeout(r)); // deja respirar a la pantalla
      }
    } catch {
      this.fallo = true;
    } finally {
      this.#trabajando = false;
    }
  }
}
export const archivo = new Archivo();

export interface Grupo {
  clave: string;
  nombre: string;
  meses: [string, number, string][];
  cantidad: number;
}

/** Juzgados, cortes y tribunales desde 2024. Son muchos: se traen por grupos, a pedido. */
class Juzgados {
  grupos = $state.raw<Grupo[]>([]);
  puestos = $state.raw<Record<string, Ficha[]>>({});
  trayendo = $state('');

  async indice() {
    if (this.grupos.length) return;
    try {
      const j: { grupos: [string, string, Grupo['meses']][] } = await json('datos/juristeca/indice.json');
      this.grupos = j.grupos.map(([clave, nombre, meses]) => ({ clave, nombre, meses, cantidad: meses.reduce((s, m) => s + m[1], 0) }));
    } catch {
      // Sin este índice, Sentencias funciona igual con el archivo principal.
    }
  }
  async alternar(g: Grupo) {
    if (this.trayendo) return;
    if (this.puestos[g.clave]) {
      const { [g.clave]: _, ...resto } = this.puestos;
      this.puestos = resto;
      return;
    }
    this.trayendo = g.clave;
    try {
      const partes = await Promise.all(g.meses.map(([mes, , huella]) => json(`datos/juristeca/${mes}.json?v=${huella}`, true)));
      this.puestos = { ...this.puestos, [g.clave]: partes.flatMap((p) => p.filas.map((x: Fila) => deArchivo(x, []))) };
    } catch {
      avisar(`No se pudo cargar ${g.nombre}. Inténtalo otra vez.`);
    }
    this.trayendo = '';
  }
}
export const juzgados = new Juzgados();

/** Archivos que se leen una vez: leyes y estadísticas. */
const leidos = new Map<string, Promise<any>>();
export function leer(nombre: 'leyes' | 'fallos'): Promise<any> {
  let p = leidos.get(nombre);
  if (!p) {
    p = json(`datos/${nombre}.json`);
    leidos.set(nombre, p);
    p.catch(() => leidos.delete(nombre));
  }
  return p;
}

export const libreta = $state(abrirLibreta(localStorage));
export function guardar() {
  try {
    guardarLibreta(localStorage, libreta);
  } catch {
    avisar('El navegador no dejó guardar. Haz una copia en Mi agenda para no perder lo último.');
  }
}
// Con el sitio abierto en dos pestañas, lo que se guarda en una se ve en la otra y ninguna pisa a la otra.
addEventListener('storage', (e) => {
  if (e.key === null || e.key.startsWith('flutter.')) Object.assign(libreta, abrirLibreta(localStorage));
});

const guardadas = $derived(new Set(libreta.expedientes.flatMap((e) => e.piezas.map(claveDe))));
export const estaGuardada = (p: Pieza) => guardadas.has(claveDe(p));
/** Lo que se está guardando en un expediente; al ponerlo se abre la ventana. */
export const guardando = $state<{ pieza: Pieza | null }>({ pieza: null });
export function crearExpediente(nombre: string): Expediente {
  libreta.expedientes.unshift({ id: Date.now().toString(36) + Math.random().toString(36).slice(2, 6), nombre: nombre.trim(), nota: '', piezas: [] });
  guardar();
  void navigator.storage?.persist?.().catch(() => {}); // pide al navegador que no lo borre para ganar espacio
  return libreta.expedientes[0];
}
export function bajar(nombre: string, tipo: string, contenido: BlobPart) {
  const a = document.createElement('a');
  a.href = URL.createObjectURL(new Blob([contenido], { type: tipo }));
  a.download = nombre;
  a.click();
  setTimeout(() => URL.revokeObjectURL(a.href), 60_000);
}

/** Aviso breve abajo, con una acción opcional. */
export const aviso = $state({ texto: '', accion: '', alPulsar: () => {} });
let reloj = 0;
export function avisar(texto: string, accion = '', alPulsar = () => {}) {
  clearTimeout(reloj);
  Object.assign(aviso, { texto, accion, alPulsar });
  reloj = window.setTimeout(() => (aviso.texto = ''), accion ? 7000 : 3500);
}
export async function copiar(texto: string, dicho: string) {
  try {
    await navigator.clipboard.writeText(texto);
    avisar(dicho);
  } catch {
    avisar('El navegador no dejó copiar. Selecciona el texto y cópialo a mano.');
  }
}

/** Si se publicó una versión más nueva del sitio, la abre. No interrumpe a quien está escribiendo. */
export async function versionNueva() {
  if (!__VERSION__ || document.activeElement?.matches('input, textarea') || document.querySelector('dialog[open]')) return;
  try {
    const r = await fetch('version.txt', { cache: 'no-store' });
    const nueva = r.ok && direccionNueva(location.href, __VERSION__, (await r.text()).trim());
    if (nueva) location.replace(nueva);
  } catch {
    // Sin conexión: se intenta de nuevo en la próxima vuelta.
  }
}
