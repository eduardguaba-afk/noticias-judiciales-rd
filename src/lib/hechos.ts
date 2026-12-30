import type { Ficha } from './datos';
import { sinTildes } from './datos';

/** Una o varias notas que cuentan lo mismo, de la más nueva a la más vieja. */
export interface Hecho {
  notas: Ficha[];
  puntos: number;
}

export const pesoTema: Record<string, number> = {
  'Muertes y uso de la fuerza': 6,
  'Agentes muertos o heridos': 6,
  'Corrupción y disciplina': 6,
  'Corrupción administrativa': 4,
  'Reforma y formación': 4,
  Nombramientos: 4,
};

/** Suma por cobertura, por mencionar al director y por el tema de más peso. */
const puntosDe = (notas: Ficha[]) =>
  Math.min(new Set(notas.map((n) => n.medio)).size - 1, 5) * 3 +
  (notas.some((n) => n.sobreDirector) ? 3 : 0) +
  Math.max(...notas.map((n) => pesoTema[n.tema] ?? 0));

/** La nota que representa al hecho: la más nueva con foto o, si ninguna tiene, la más nueva. */
export const portada = (notas: Ficha[]) => notas.find((n) => n.imagen) ?? notas[0];

const VACIAS = new Set(
  ('de del la el los las un una en y a al por para con que se su sus tras lo es son fue ser como mas sobre entre o e no video dice').split(' '),
);

/** Verbos distintos que los medios usan para lo mismo, ya recortados a 6 letras. */
const SINONIMOS: Record<string, string> = {
  separa: 'desvin', separo: 'desvin', cancel: 'desvin',
  arrest: 'apresa', captur: 'apresa', detien: 'apresa',
  fallec: 'muere', muerto: 'muere', muerta: 'muere', muerte: 'muere', mueren: 'muere',
};

/** Palabras del titular recortadas a 6 letras: «desvincula» y «desvinculados» cuentan como la misma. */
const raicesDe = (titulo: string) =>
  new Set(
    sinTildes(titulo)
      .split(/[^a-z0-9]+/)
      .filter((p) => p.length > 1 && !VACIAS.has(p))
      .map((p) => p.slice(0, 6))
      .map((p) => SINONIMOS[p] ?? p),
  );

/**
 * Agrupa titulares parecidos publicados con pocos días de diferencia. Las palabras raras
 * («Ecológica», «508») pesan mucho más que las comunes («policía», «agentes»).
 */
export function agrupar(noticias: Ficha[], umbral = 0.44, dias = 3): Hecho[] {
  const orden = [...noticias].sort((a, b) => b.publicada - a.publicada);
  const raices = orden.map((n) => raicesDe(n.titulo));
  const frecuencia = new Map<string, number>();
  for (const r of raices) for (const p of r) frecuencia.set(p, (frecuencia.get(p) ?? 0) + 1);
  const peso = new Map([...frecuencia].map(([p, n]) => [p, (Math.log((orden.length + 1) / n) + 0.1) ** 2]));
  const norma = raices.map((r) => Math.sqrt([...r].reduce((s, p) => s + peso.get(p)!, 0)));
  const parecido = (a: number, b: number) => {
    let s = 0;
    for (const p of raices[a]) if (raices[b].has(p)) s += peso.get(p)!;
    return s && s / (norma[a] * norma[b]);
  };
  const ventana = dias * DIA_MS;
  const grupos: number[][] = [];
  orden.forEach((n, i) => {
    let mejor: number[] | undefined;
    let maximo = umbral;
    for (let k = grupos.length - 1; k >= 0; k--) {
      const g = grupos[k];
      if (Math.floor((orden[g.at(-1)!].publicada - n.publicada) / 3_600_000) * 3_600_000 > ventana) continue;
      // Mitad la nota más parecida, mitad el promedio del grupo: evita encadenar hechos distintos.
      const ps = g.map((j) => parecido(i, j));
      const s = (Math.max(...ps) + ps.reduce((a, b) => a + b, 0) / ps.length) / 2;
      if (s >= maximo) {
        maximo = s;
        mejor = g;
      }
    }
    if (mejor) mejor.push(i);
    else grupos.push([i]);
  });
  return grupos.map((g) => {
    const notas = g.map((i) => orden[i]);
    return { notas, puntos: puntosDe(notas) };
  });
}
const DIA_MS = 86_400_000;

/** Los hechos con alguna nota que pasa los filtros, y solo esas notas, del más nuevo al más viejo. */
export function visibles(hechos: Hecho[], filtradas: Set<Ficha>): Hecho[] {
  return hechos
    .map((h) => ({ notas: h.notas.filter((n) => filtradas.has(n)), puntos: h.puntos }))
    .filter((h) => h.notas.length)
    .sort((a, b) => b.notas[0].publicada - a.notas[0].publicada);
}

/** Solo los hechos importantes, de mayor a menor peso. */
export const porImportancia = (xs: Hecho[]) =>
  xs.filter((h) => h.puntos >= 6).sort((a, b) => b.puntos - a.puntos || b.notas[0].publicada - a.notas[0].publicada);
