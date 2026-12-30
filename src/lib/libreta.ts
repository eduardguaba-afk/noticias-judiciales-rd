/** Lo que cada persona guarda en su propio teléfono o PC. No se envía a ningún sitio. */
export interface Fecha {
  tipo: string;
  /** Día y hora locales: 2027-01-15T09:00:00.000 */
  cuando: string;
  nota: string;
}
export interface Libreta {
  fechas: Fecha[];
  /** Texto seguido → cuántos resultados había la última vez que se miró. */
  alertas: [string, number][];
}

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
});

export function guardarLibreta(almacen: Storage, l: Libreta) {
  l.fechas.sort((a, b) => a.cuando.localeCompare(b.cuando));
  almacen.setItem(clave('fechas'), JSON.stringify(JSON.stringify(l.fechas.map((f) => [f.tipo, f.cuando, f.nota]))));
  almacen.setItem(clave('alertas'), JSON.stringify(JSON.stringify(l.alertas)));
}

export function falta(cuando: string, ahora = new Date()): string {
  const d = new Date(cuando);
  const dia = (x: Date) => Date.UTC(x.getFullYear(), x.getMonth(), x.getDate());
  const n = (dia(d) - dia(ahora)) / 86_400_000;
  if (n === 0) return 'Hoy';
  if (n === 1) return 'Mañana';
  if (n > 1) return `Faltan ${n} días`;
  return n === -1 ? 'Fue ayer' : `Pasó hace ${-n} días`;
}
