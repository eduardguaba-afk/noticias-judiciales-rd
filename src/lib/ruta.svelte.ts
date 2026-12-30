import { flushSync, tick } from 'svelte';
import { pideLey } from './datos';
import { SECCIONES, type Vista } from './secciones';

/** Lo que se está viendo: sección, búsqueda y filtros. Todo va en la dirección, así se puede compartir y «Atrás» lo recuerda. */
export interface Ruta {
  vista: Vista;
  q: string;
  tema: string;
  medio: string;
  dias: number;
  ano: number;
  ver: string;
}

function leer(hash: string): Ruta {
  const [camino, consulta] = hash.replace(/^#?\/?/, '').split('?');
  const p = new URLSearchParams(consulta);
  return {
    vista: SECCIONES.find((s) => s.id === camino)?.id ?? 'inicio',
    q: p.get('q') ?? '',
    tema: p.get('tema') ?? '',
    medio: p.get('medio') ?? '',
    dias: Number(p.get('dias')) || 0,
    ano: Number(p.get('ano')) || 0,
    ver: p.get('ver') ?? '',
  };
}

export function enlace(vista: Vista, filtros: Partial<Omit<Ruta, 'vista'>> = {}): string {
  const p = new URLSearchParams();
  for (const [k, v] of Object.entries(filtros)) if (v) p.set(k, String(v));
  const consulta = p.toString().replaceAll('+', '%20');
  return `#/${vista === 'inicio' ? '' : vista}${consulta && `?${consulta}`}`;
}

export const ruta: Ruta = $state(leer(location.hash));

/** Cambia búsqueda o filtros sin llenar el historial de pasos intermedios. */
export function filtrarPor(cambios: Partial<Omit<Ruta, 'vista'>>) {
  Object.assign(ruta, cambios);
  const { vista, ...resto } = ruta;
  history.replaceState(history.state, '', enlace(vista, resto));
  actual = location.hash;
}

export const ir = (vista: Vista, filtros?: Partial<Omit<Ruta, 'vista'>>) => {
  location.hash = enlace(vista, filtros);
};

/** Desde cualquier buscador general: las leyes van a Leyes y lo demás a Sentencias. */
export const buscar = (q: string) => {
  if (q.trim()) ir(pideLey(q) ? 'leyes' : 'sentencias', { q: q.trim() });
};

/** Cuántas filas y qué altura tenía cada página, para volver al mismo punto con «Atrás». */
const memoria = new Map<string, { y: number; filas: number }>();
export const FILAS = 40;
export const paso = $state({ filas: FILAS });
let actual = location.hash;
let atras = false;

export function vigilarRuta() {
  history.scrollRestoration = 'manual';
  addEventListener('scroll', () => memoria.set(actual, { y: scrollY, filas: paso.filas }), { passive: true });
  // Un enlace también dispara popstate; lo que distingue a «Atrás» es que la entrada ya tenía marca.
  addEventListener('popstate', (e) => (atras = e.state?.visto === true));
  history.replaceState({ visto: true }, '');
  addEventListener('hashchange', async () => {
    const nueva = leer(location.hash);
    const antes = ruta.vista;
    const recuerdo = atras ? memoria.get(location.hash) : undefined;
    atras = false;
    actual = location.hash;
    const cambiar = () => {
      paso.filas = recuerdo?.filas ?? FILAS;
      Object.assign(ruta, nueva);
      flushSync();
      scrollTo(0, recuerdo?.y ?? 0);
    };
    if (antes !== nueva.vista && document.startViewTransition && !matchMedia('(prefers-reduced-motion: reduce)').matches) {
      await document.startViewTransition(cambiar).updateCallbackDone;
    } else cambiar();
    history.replaceState({ visto: true }, '');
    await tick();
    // El lector de pantalla anuncia la sección nueva.
    if (antes !== nueva.vista) document.querySelector<HTMLElement>('main h1')?.focus({ preventScroll: true });
  });
}
