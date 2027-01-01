import { partesNorma } from '../src/lib/textos';
import { describe, expect, it, test } from 'vitest';
import type { Fila } from '../src/lib/datos';
import { coincidencias, deArchivo, deJson, direccionNueva, filtrar, pideLey, unir } from '../src/lib/datos';
import { agrupar, porImportancia, portada, visibles } from '../src/lib/hechos';
import { deFicha, deNorma, enTexto, enWord } from '../src/lib/expedientes';
import { type Libreta, abrirLibreta, enGoogle, falta, guardarLibreta, hacerCopia, leerCopia, paraCalendario, sumarCopia } from '../src/lib/libreta';
import { cita, hora, tituloDia } from '../src/lib/textos';

const f = (tipo: string, titulo: string, dia: number, mas: object = {}) =>
  deJson({
    tipo,
    titulo,
    url: `https://a.do/${encodeURIComponent(titulo)}`,
    medio: 'CDN',
    resumen: tipo === 'sentencia' ? 'Recurso de la parte recurrente' : '',
    referencia: tipo === 'noticia' ? '' : 'SCJ-TS-26-0001',
    tema: 'Amparo',
    publicada: `2026-12-${String(dia).padStart(2, '0')}T12:00:00-04:00`,
    ...mas,
  });
const lista = [
  f('noticia', 'Tribunal aplaza audiencia', 28, { tema: 'Juicios y audiencias' }),
  f('sentencia', 'Sentencia TC/1553/26', 27, { medio: 'Tribunal Constitucional', policial: true }),
  f('sentencia', 'Sentencia TC/1001/26', 2, { medio: 'Tribunal Constitucional', tema: 'Hábeas data' }),
  f('jurisprudencia', 'Casación, Plazo', 1, {
    medio: 'Suprema Corte, Tercera Sala',
    tema: 'Casación',
    criterio: 'El plazo corre desde la notificación.',
  }),
];
const filaPN: Fila = ['SCJ, Tercera Sala', 'SCJ-TS-24-2722', '2024-12-27', 'Administrativo y tributario', 'José Núñez Peña', 'Policía Nacional', 'Casa', '0#12'];
const filaMes: Fila = ['SCJ, Segunda Sala', '001-022-2025-SRES-00638', '2025-04', 'Penal', '', '', 'Admisible', '0#7'];

test('la portada distingue leyes de sentencias', () => {
  for (const x of ['590-16', 'Ley 590-16', 'decreto 20-22', 'Reglamento uso de la fuerza', 'código penal', 'Constitución'])
    expect(pideLey(x), x).toBe(true);
  for (const x of ['José Leyba', 'SCJ-SS-25-0094', 'amparo', '030-2024-SSEN-00409']) expect(pideLey(x), x).toBe(false);
});

test('filtra por texto sin tildes, número, tema y fecha', () => {
  expect(filtrar(lista, { texto: 'habeas' }).map((x) => x.titulo)).toEqual(['Sentencia TC/1001/26']);
  expect(filtrar(lista, { texto: 'tc/1553/26' })).toHaveLength(1);
  expect(filtrar(lista, { texto: 'notificacion plazo' })).toHaveLength(1);
  expect(filtrar(lista, { tema: 'Casación' })).toHaveLength(1);
  expect(filtrar(lista, { dias: 7, hoy: Date.UTC(2026, 11, 28) })).toHaveLength(2);
  expect(filtrar(lista, { dias: 1, hoy: Date.UTC(2026, 11, 28) })).toHaveLength(1);
});

test('marca la parte buscada sin importar tildes ni mayúsculas', () => {
  const m = (t: string, b: string) => coincidencias(t, b).map(([i, j]) => t.slice(i, j));
  expect(m('Recurso de José Núñez Peña contra la Policía', 'jose nunez')).toEqual(['José Núñez']);
  expect(m('Núñez Peña, José Antonio', 'jose nuñez')).toEqual(['Núñez', 'José']);
  expect(m('Ana Mariana', 'ana')).toEqual(['Ana']);
  expect(m('Lo que sea (S.R.L.)', '(s.r')).toEqual(['(S.R']);
  expect(m('Nada', '')).toEqual([]);
});

test('lee las filas del archivo', () => {
  const a = deArchivo(filaPN, ['https://a.do/b.pdf']), b = deArchivo(filaMes, ['https://a.do/b.pdf']);
  expect([a.url, a.policial, a.conDia, a.titulo]).toEqual(['https://a.do/b.pdf#page=12', true, true, 'Sentencia SCJ-TS-24-2722']);
  expect([b.titulo, b.conDia, new Date(b.publicada).getUTCMonth()]).toEqual(['Resolución 001-022-2025-SRES-00638', false, 3]);
  expect(filtrar([a, b], { ano: 2024 })).toEqual([a]);
  expect(cita(a)).toContain('Recurrente: José Núñez Peña. Recurrido: Policía Nacional. https://a.do/b.pdf#page=12');
  expect(deArchivo([...filaMes.slice(0, 7), '@530321'] as unknown as Fila, []).url).toBe('https://juristeca.edu.do/base/domenj/documents/530321');
  const ministerio = [...filaPN] as Fila;
  ministerio[5] = 'Ministerio de Interior y Policía';
  expect(deArchivo(ministerio, ['x']).policial).toBe(false);
});

describe('hechos', () => {
  it('agrupa noticias iguales y elige la que tiene foto', () => {
    const h = agrupar([
      f('noticia', 'Tribunal condena a Ayuntamiento de San Cristóbal por explosión', 22),
      f('noticia', 'Condenan al Ayuntamiento de San Cristóbal por la explosión', 22, { medio: 'Acento', imagen: 'https://a.do/f.jpg' }),
      f('noticia', 'Aplazan juicio por robo en Azua', 22),
    ]);
    expect(h.map((x) => x.notas.length).sort()).toEqual([1, 2]);
    expect(portada(h.find((x) => x.notas.length === 2)!.notas).medio).toBe('Acento');
  });
  it('une policiales y judiciales sin repetir, y ordena lo importante', () => {
    const n = (titulo: string, url: string, mas = {}) => ({ tipo: 'noticia', titulo, url, medio: 'CDN', tema: 'Otras', publicada: '2026-12-28T12:00:00-04:00', ...mas });
    const u = unir(
      [n('Corte confirma condena', '1'), n('Juicio al exagente', '2'), n('Corte confirma la condena (titular viejo)', '1')],
      [n('Juicio al exagente', '2', { sobre_director: false }), n('Director visita Santiago', '3', { sobre_director: true }), n('Muere hombre en operativo', '4', { tema: 'Muertes y uso de la fuerza' })],
    ).map(deJson);
    const ver = (p: (x: (typeof u)[0]) => boolean) => u.filter(p).map((x) => x.url);
    expect(ver(() => true)).toEqual(['1', '2', '3', '4']);
    expect(u[0].titulo).toBe('Corte confirma condena');
    expect(ver((x) => x.policial)).toEqual(['2', '3', '4']);
    expect(ver((x) => x.judicial)).toEqual(['1', '2']);
    expect(ver((x) => x.sobreDirector)).toEqual(['3']);
    expect(porImportancia(visibles(agrupar(u), new Set(u))).map((h) => h.notas[0].url)).toEqual(['4']);
  });
});

test('arma la cita', () => {
  expect(cita(lista[3])).toMatch(
    /^«El plazo corre desde la notificación.» \(Suprema Corte de Justicia, Tercera Sala, sentencia núm. SCJ-TS-26-0001, 1 de diciembre de 2026\)\./,
  );
  expect(cita(lista[1])).toContain('sentencia TC/1553/26, expediente SCJ-TS-26-0001, publicada el 27 de diciembre de 2026.');
});

test('fechas en hora dominicana', () => {
  const ms = deJson({ tipo: 'noticia', publicada: '2026-12-30T00:04:53+00:00' }).publicada;
  expect(hora(ms)).toBe('8:04 p.\u00a0m.');
  expect(tituloDia(ms, Date.UTC(2026, 11, 29))).toBe('Hoy');
  expect(tituloDia(ms, Date.UTC(2026, 11, 31))).toBe('Martes 29 de diciembre');
  expect(tituloDia(ms, Date.UTC(2027, 0, 5))).toBe('Martes 29 de diciembre de 2026');
});

test('detecta una versión publicada más nueva sin entrar en bucle', () => {
  const u = 'https://x.github.io/app/#/leyes';
  expect(direccionNueva(u, 'a', 'b')).toBe('https://x.github.io/app/?v=b#/leyes');
  expect(direccionNueva(u, 'a', 'a')).toBeNull();
  expect(direccionNueva('https://x.github.io/app/?v=b', 'a', 'b')).toBeNull();
  expect(direccionNueva(u, '', 'b')).toBeNull();
});

test('la agenda lee lo que guardó la versión anterior y lo conserva igual', () => {
  const m = new Map<string, string>([
    ['flutter.fechas', JSON.stringify('[["Audiencia","2027-01-15T09:00:00.000","Caso Pérez"]]')],
    ['flutter.alertas', JSON.stringify('[["policia",3]]')],
  ]);
  const almacen = { getItem: (k: string) => m.get(k) ?? null, setItem: (k: string, v: string) => void m.set(k, v) } as unknown as Storage;
  const l = abrirLibreta(almacen);
  expect(l).toEqual({ fechas: [{ tipo: 'Audiencia', cuando: '2027-01-15T09:00:00.000', nota: 'Caso Pérez' }], alertas: [['policia', 3]], expedientes: [] });
  l.fechas.push({ tipo: 'Plazo', cuando: '2027-01-02T09:00:00.000', nota: 'Antes' });
  guardarLibreta(almacen, l);
  expect(abrirLibreta(almacen).fechas.map((x) => x.nota)).toEqual(['Antes', 'Caso Pérez']);
  expect(falta('2027-01-15T09:00:00.000', new Date(2027, 0, 14, 23))).toBe('Mañana');
  expect(falta('2027-01-15T09:00:00.000', new Date(2027, 0, 18))).toBe('Pasó hace 3 días');
});

const caso = (): Libreta => ({
  fechas: [{ tipo: 'Audiencia', cuando: '2027-01-15T21:30:00.000', nota: 'Caso Pérez; sala 2, piso 3' }],
  alertas: [['policia', 3]],
  expedientes: [{ id: 'a1', nombre: 'Pérez & Cía <2>', nota: 'Mi plan', piezas: [{ ...deFicha(lista[1]), nota: 'Clave' }, deNorma({ titulo: 'Ley núm. 107-13, sobre los Derechos', url: 'https://a.do/ley?x=1&y=2' })] }],
});

test('la copia de seguridad va y vuelve igual, y se suma sin repetir ni perder notas', () => {
  const l = caso();
  const copia = leerCopia(hacerCopia(l))!;
  expect(copia).toEqual(l);
  expect(sumarCopia(l, copia)).toEqual(l);
  expect(sumarCopia({ fechas: [], alertas: [], expedientes: [] }, copia)).toEqual(l);
  const otro = caso();
  otro.expedientes[0].nota = 'Otra idea';
  otro.expedientes[0].piezas = [deFicha(lista[2])];
  const junto = sumarCopia(l, otro);
  expect(junto.expedientes[0].nota).toBe('Mi plan\n\nOtra idea');
  expect(junto.expedientes[0].piezas.map((p) => p.nota)).toEqual(['Clave', '', '']);
  expect(junto.fechas).toHaveLength(1);
});

test('rechaza archivos ajenos y limpia enlaces peligrosos', () => {
  for (const x of ['', 'hola', '[]', 'null', '{"fechas":[]}']) expect(leerCopia(x), x).toBeNull();
  const malo = caso();
  malo.expedientes[0].piezas[0].url = 'javascript:alert(1)';
  malo.fechas[0].cuando = 'ayer';
  const limpio = leerCopia(hacerCopia(malo))!;
  expect(limpio.fechas).toEqual([]);
  expect(limpio.expedientes[0].piezas).toHaveLength(1);
  expect(leerCopia('{"app":"monitor-judicial-rd"}')).toEqual({ fechas: [], alertas: [], expedientes: [] });
});

test('el calendario lleva la hora dominicana y líneas cortas', () => {
  const f = { ...caso().fechas[0], nota: `Caso Pérez; sala 2, ${'ñ'.repeat(90)}` };
  const ics = paraCalendario(f);
  expect(ics).toContain('DTSTART:20270116T013000Z\r\nDTEND:20270116T023000Z');
  expect(ics).toContain('SUMMARY:Audiencia: Caso Pérez\\; sala 2\\, ');
  for (const l of ics.split('\r\n')) expect(new TextEncoder().encode(l).length).toBeLessThanOrEqual(75);
  expect(new URL(enGoogle(f)).searchParams.get('dates')).toBe('20270116T013000Z/20270116T023000Z');
});

test('saca las citas sin notas, salvo que se pidan', () => {
  const e = caso().expedientes[0];
  expect(enTexto(e)).toMatch(/^Sentencias\n1\. Tribunal Constitucional, sentencia TC\/1553\/26.*\n\nLeyes y normas\n1\. Ley núm\. 107-13/s);
  const ver = (notas: boolean) => new TextDecoder().decode(enWord(e, notas, Date.UTC(2026, 11, 31)));
  expect(ver(false)).toContain('Pérez &amp; Cía &lt;2&gt;');
  expect(ver(false)).not.toMatch(/Mi plan|Clave/);
  expect(ver(true)).toMatch(/Mi plan[\s\S]*Clave/);
});

test('separa clase, número y texto de una norma', () => {
  expect(partesNorma('Ley núm. 107-13, sobre los Derechos')).toEqual({ clase: 'Ley', numero: '107-13', texto: 'Sobre los Derechos' });
  expect(partesNorma('Ley Núm. 3-25 que designa')).toEqual({ clase: 'Ley', numero: '3-25', texto: 'Que designa' });
  expect(partesNorma('Constitución de la República Dominicana 2024')).toEqual({ clase: 'Constitución', numero: '2024', texto: 'De la República Dominicana' });
  expect(partesNorma('Compendio de Políticas')).toEqual({ clase: '', numero: '', texto: 'Compendio de Políticas' });
});
