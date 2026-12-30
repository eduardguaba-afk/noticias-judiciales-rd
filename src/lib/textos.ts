import type { Ficha } from './datos';
import { DIA, diaDe, hoyRD } from './datos';

const MESES = 'enero febrero marzo abril mayo junio julio agosto septiembre octubre noviembre diciembre'.split(' ');
const DIAS = 'domingo lunes martes miércoles jueves viernes sábado'.split(' ');
const numero = new Intl.NumberFormat('en');

export const miles = (n: number) => numero.format(n);
export const mayuscula = (t: string) => t.charAt(0).toUpperCase() + t.slice(1);
const minuscula = (t: string) => t.charAt(0).toLowerCase() + t.slice(1);

/** Las fechas llegan ya en hora dominicana, por eso se leen con las funciones UTC. */
export const mesAno = (ms: number) => `${MESES[new Date(ms).getUTCMonth()]} de ${new Date(ms).getUTCFullYear()}`;
export const diaMes = (ms: number) => `${new Date(ms).getUTCDate()} de ${MESES[new Date(ms).getUTCMonth()]}`;
export const diaMesAno = (ms: number) => `${new Date(ms).getUTCDate()} de ${mesAno(ms)}`;
export const diaSemana = (ms: number) => DIAS[new Date(ms).getUTCDay()];
export function hora(ms: number) {
  const f = new Date(ms), h = f.getUTCHours();
  return `${h % 12 || 12}:${String(f.getUTCMinutes()).padStart(2, '0')} ${h < 12 ? 'a.' : 'p.'}\u00a0m.`;
}
export const fechaDe = (f: Ficha) => (f.conDia ? diaMesAno(f.publicada) : mesAno(f.publicada));

export function tituloDia(ms: number, hoy = hoyRD()) {
  const hace = (hoy - diaDe(ms)) / DIA;
  if (hace === 0) return 'Hoy';
  if (hace === 1) return 'Ayer';
  const esteAno = new Date(ms).getUTCFullYear() === new Date(hoy).getUTCFullYear();
  return mayuscula(`${diaSemana(ms)} ${esteAno ? diaMes(ms) : diaMesAno(ms)}`);
}

/** Texto listo para pegar en un escrito. */
export function cita(f: Ficha): string {
  const fecha = fechaDe(f);
  if (f.tipo === 'sentencia' && f.medio !== 'Tribunal Constitucional') {
    return [
      `${f.medio.replace('SCJ', 'Suprema Corte de Justicia')}, ${minuscula(f.titulo)}, ${fecha}.`,
      f.recurrente && `Recurrente: ${f.recurrente}.`,
      f.recurrido && `Recurrido: ${f.recurrido}.`,
      f.url,
    ]
      .filter(Boolean)
      .join(' ');
  }
  if (f.tipo === 'jurisprudencia') {
    const corte = f.medio.replace('Suprema Corte', 'Suprema Corte de Justicia');
    return `«${f.criterio}» (${corte}${f.referencia && `, sentencia núm. ${f.referencia}`}, ${fecha}). ${f.url}`;
  }
  return `${f.medio}, ${minuscula(f.titulo)}${f.referencia && `, expediente ${f.referencia}`}, publicada el ${fecha}. ${f.resumen} ${f.url}`;
}
