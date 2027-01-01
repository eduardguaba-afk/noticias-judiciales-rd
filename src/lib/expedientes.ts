import type { Ficha } from './datos';
import type { Clase, Expediente, Pieza } from './libreta';
import { cita, diaMesAno, fechaDe } from './textos';

export const deFicha = (f: Ficha): Pieza => ({
  clase: f.tipo === 'jurisprudencia' ? 'criterio' : 'sentencia',
  titulo: f.titulo,
  url: f.url,
  dato: `${f.medio}, ${fechaDe(f)}`,
  cita: cita(f).replace(f.url, '').trim(),
  nota: '',
});
export const deNorma = (x: { titulo: string; url: string }): Pieza => ({ clase: 'norma', titulo: x.titulo, url: x.url, dato: '', cita: `${x.titulo.trim().replace(/\.$/, '')}.`, nota: '' });

const GRUPOS: [Clase, string][] = [['sentencia', 'Sentencias'], ['criterio', 'Jurisprudencia'], ['norma', 'Leyes y normas']];
export const porGrupos = (piezas: Pieza[]) =>
  GRUPOS.map(([clase, nombre]) => ({ nombre, piezas: piezas.filter((p) => p.clase === clase) })).filter((g) => g.piezas.length);

/** Todas las citas en texto, numeradas, para pegar donde sea. */
export const enTexto = (e: Expediente) =>
  porGrupos(e.piezas).map((g) => `${g.nombre}\n${g.piezas.map((p, i) => `${i + 1}. ${p.cita} ${p.url}`).join('\n')}`).join('\n\n');

/* Documento de Word: un .docx es un ZIP con unos pocos XML. Se arma aquí para no cargar una librería. */
const xml = (t: string) =>
  // eslint-disable-next-line no-control-regex
  t.replace(/[\u0000-\u0008\u000b\u000c\u000e-\u001f\ufffe\uffff]/g, '').replace(/[<>&"]/g, (c) => ({ '<': '&lt;', '>': '&gt;', '&': '&amp;', '"': '&quot;' })[c]!);
const letras = (t: string, forma = '') =>
  t.split('\n').map((l, i) => `<w:r>${forma && `<w:rPr>${forma}</w:rPr>`}${i ? '<w:br/>' : ''}<w:t xml:space="preserve">${xml(l)}</w:t></w:r>`).join('');
const parrafo = (dentro: string, estilo = '') => `<w:p>${estilo && `<w:pPr><w:pStyle w:val="${estilo}"/></w:pPr>`}${dentro}</w:p>`;

export function enWord(e: Expediente, conNotas: boolean, hoy: number): Uint8Array<ArrayBuffer> {
  const enlaces: string[] = [];
  const enlace = (url: string) => `<w:hyperlink r:id="u${enlaces.push(url)}"><w:r><w:rPr><w:color w:val="875800"/><w:u w:val="single"/></w:rPr><w:t>${xml(url)}</w:t></w:r></w:hyperlink>`;
  const cuerpo = [parrafo(letras(e.nombre), 'Title'), parrafo(letras(`Citas reunidas el ${diaMesAno(hoy)}`, '<w:color w:val="636363"/>'))];
  if (conNotas && e.nota.trim()) cuerpo.push(parrafo(letras('Notas del caso'), 'Heading1'), parrafo(letras(e.nota.trim())));
  for (const g of porGrupos(e.piezas)) {
    cuerpo.push(parrafo(letras(g.nombre), 'Heading1'));
    g.piezas.forEach((p, i) => {
      cuerpo.push(parrafo(`${letras(`${i + 1}. `, '<w:b/>')}${letras(p.cita)}`), parrafo(enlace(p.url), 'Detalle'));
      if (conNotas && p.nota.trim()) cuerpo.push(parrafo(letras('Nota: ', '<w:b/>') + letras(p.nota.trim()), 'Detalle'));
    });
  }
  const W = 'xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main"';
  const REL = 'http://schemas.openxmlformats.org/officeDocument/2006/relationships';
  const PAQ = 'http://schemas.openxmlformats.org/package/2006';
  const TIPO = 'application/vnd.openxmlformats-officedocument.wordprocessingml';
  const estilo = (id: string, nombre: string, p: string, r: string) =>
    `<w:style w:type="paragraph" w:styleId="${id}"><w:name w:val="${nombre}"/><w:basedOn w:val="Normal"/><w:next w:val="Normal"/><w:qFormat/><w:pPr>${p}</w:pPr><w:rPr>${r}</w:rPr></w:style>`;
  const C = '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>';
  return comprimir({
    '[Content_Types].xml': `${C}<Types xmlns="${PAQ}/content-types"><Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/><Default Extension="xml" ContentType="application/xml"/><Override PartName="/word/document.xml" ContentType="${TIPO}.document.main+xml"/><Override PartName="/word/styles.xml" ContentType="${TIPO}.styles+xml"/></Types>`,
    '_rels/.rels': `${C}<Relationships xmlns="${PAQ}/relationships"><Relationship Id="d" Type="${REL}/officeDocument" Target="word/document.xml"/></Relationships>`,
    'word/_rels/document.xml.rels': `${C}<Relationships xmlns="${PAQ}/relationships"><Relationship Id="e" Type="${REL}/styles" Target="styles.xml"/>${enlaces.map((u, i) => `<Relationship Id="u${i + 1}" Type="${REL}/hyperlink" Target="${xml(u)}" TargetMode="External"/>`).join('')}</Relationships>`,
    'word/styles.xml': `${C}<w:styles ${W}><w:docDefaults><w:rPrDefault><w:rPr><w:rFonts w:ascii="Times New Roman" w:hAnsi="Times New Roman" w:cs="Times New Roman"/><w:sz w:val="24"/><w:lang w:val="es-DO"/></w:rPr></w:rPrDefault><w:pPrDefault><w:pPr><w:spacing w:after="120" w:line="276" w:lineRule="auto"/></w:pPr></w:pPrDefault></w:docDefaults><w:style w:type="paragraph" w:default="1" w:styleId="Normal"><w:name w:val="Normal"/><w:qFormat/></w:style>${estilo('Title', 'Title', '<w:spacing w:after="60"/>', '<w:b/><w:sz w:val="36"/>')}${estilo('Heading1', 'heading 1', '<w:keepNext/><w:spacing w:before="320" w:after="120"/><w:outlineLvl w:val="0"/>', '<w:b/><w:sz w:val="28"/>')}${estilo('Detalle', 'Detalle', '<w:spacing w:after="180"/><w:ind w:left="360"/>', '<w:sz w:val="20"/>')}</w:styles>`,
    'word/document.xml': `${C}<w:document ${W} xmlns:r="${REL}"><w:body>${cuerpo.join('')}<w:sectPr><w:pgSz w:w="12240" w:h="15840"/><w:pgMar w:top="1440" w:right="1440" w:bottom="1440" w:left="1440" w:header="720" w:footer="720" w:gutter="0"/></w:sectPr></w:body></w:document>`,
  });
}

const TABLA = Uint32Array.from({ length: 256 }, (_, n) => {
  for (let k = 0; k < 8; k++) n = n & 1 ? 0xedb88320 ^ (n >>> 1) : n >>> 1;
  return n;
});
function crc(datos: Uint8Array) {
  let c = ~0;
  for (const b of datos) c = TABLA[(c ^ b) & 255] ^ (c >>> 8);
  return ~c >>> 0;
}
/** ZIP sin comprimir: los archivos uno tras otro y al final el índice. */
function comprimir(archivos: Record<string, string>): Uint8Array<ArrayBuffer> {
  const partes: Uint8Array[] = [], indice: Uint8Array[] = [];
  let lugar = 0;
  const campos = (...xs: [number, number][]) => {
    const v = new DataView(new ArrayBuffer(xs.reduce((s, x) => s + x[0], 0)));
    let i = 0;
    for (const [largo, n] of xs) {
      if (largo === 2) v.setUint16(i, n, true);
      else v.setUint32(i, n, true);
      i += largo;
    }
    return new Uint8Array(v.buffer);
  };
  for (const [ruta, contenido] of Object.entries(archivos)) {
    const nombre = new TextEncoder().encode(ruta), datos = new TextEncoder().encode(contenido);
    // Versión, UTF-8, sin comprimir, hora, 1 de enero de 1980, suma, tamaños, largo del nombre y extra.
    const comun: [number, number][] = [[2, 20], [2, 0x800], [2, 0], [2, 0], [2, 33], [4, crc(datos)], [4, datos.length], [4, datos.length], [2, nombre.length], [2, 0]];
    const cabeza = campos([4, 0x04034b50], ...comun);
    partes.push(cabeza, nombre, datos);
    indice.push(campos([4, 0x02014b50], [2, 20], ...comun, [2, 0], [2, 0], [2, 0], [4, 0], [4, lugar]), nombre);
    lugar += cabeza.length + nombre.length + datos.length;
  }
  const largo = indice.reduce((s, x) => s + x.length, 0), n = Object.keys(archivos).length;
  const todo = [...partes, ...indice, campos([4, 0x06054b50], [2, 0], [2, 0], [2, n], [2, n], [4, largo], [4, lugar], [2, 0])];
  const salida = new Uint8Array(todo.reduce((s, x) => s + x.length, 0));
  let i = 0;
  for (const x of todo) {
    salida.set(x, i);
    i += x.length;
  }
  return salida;
}
