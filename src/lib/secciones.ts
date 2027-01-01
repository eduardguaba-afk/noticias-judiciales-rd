import {
  mdiBadgeAccountOutline, mdiBank, mdiBookOpenPageVariant, mdiCashRemove, mdiCalendarText, mdiChartBar, mdiFolderOutline, mdiFormatQuoteClose,
  mdiGavel, mdiHome, mdiLockOutline, mdiNewspaperVariantOutline, mdiPoliceBadge, mdiScaleBalance, mdiSchoolOutline, mdiShieldOutline, mdiAlertOutline,
} from '@mdi/js';

export const DEPARTAMENTO = 'Departamento de Litigación y Defensoría Policial';
export const SITIO = 'Monitor judicial RD';

export const SECCIONES = [
  { id: 'inicio', menu: 'Inicio', titulo: 'Inicio', para: '', icono: mdiHome },
  { id: 'sentencias', menu: 'Sentencias', titulo: 'Sentencias', para: 'Por parte, número, tribunal y año. El nombre buscado sale en amarillo.', icono: mdiGavel },
  { id: 'leyes', menu: 'Leyes', titulo: 'Leyes y decretos', para: 'Constitución, códigos, leyes y decretos policiales.', icono: mdiBookOpenPageVariant },
  { id: 'jurisprudencia', menu: 'Jurisprudencia', titulo: 'Jurisprudencia', para: 'Criterios de la Suprema Corte y la sentencia de donde salen.', icono: mdiFormatQuoteClose },
  { id: 'fallos', menu: 'Cómo fallan', titulo: 'Cómo fallan', para: 'Qué decide cada sala y cada juez, en porcentajes.', icono: mdiScaleBalance },
  { id: 'policia', menu: 'Policía', titulo: 'Policía', para: 'Decisiones de los tribunales que mencionan a la Policía.', icono: mdiPoliceBadge },
  { id: 'noticias', menu: 'Noticias', titulo: 'Noticias', para: 'Policiales y judiciales, de la prensa y de las instituciones.', icono: mdiNewspaperVariantOutline },
  { id: 'expedientes', menu: 'Expedientes', titulo: 'Expedientes', para: 'Las sentencias y leyes de cada caso, con tus notas y las citas listas.', icono: mdiFolderOutline },
  { id: 'agenda', menu: 'Mi agenda', titulo: 'Mi agenda', para: 'Tus audiencias, plazos y alertas, solo en tu dispositivo.', icono: mdiCalendarText },
  { id: 'resumen', menu: 'Resumen', titulo: 'Resumen', para: 'Los temas y materias que más se repiten.', icono: mdiChartBar },
] as const;
export type Vista = (typeof SECCIONES)[number]['id'];

/** Icono de las noticias que el medio publica sin foto. */
export const ICONO_TEMA: Record<string, string> = {
  'Tribunal Constitucional': mdiBank,
  'Suprema Corte y Poder Judicial': mdiBank,
  'Corrupción administrativa': mdiCashRemove,
  'Corrupción y disciplina': mdiCashRemove,
  'Medidas de coerción': mdiLockOutline,
  'Leyes y códigos': mdiBookOpenPageVariant,
  'Institucional y otras': mdiPoliceBadge,
  'Operativos y capturas': mdiPoliceBadge,
  'Seguridad ciudadana': mdiShieldOutline,
  'Reforma y formación': mdiSchoolOutline,
  Nombramientos: mdiBadgeAccountOutline,
  'Muertes y uso de la fuerza': mdiAlertOutline,
  'Agentes muertos o heridos': mdiAlertOutline,
};

export const FUENTES = [
  ['Poder Judicial', 'https://poderjudicial.gob.do/'],
  ['Tribunal Constitucional', 'https://www.tribunalconstitucional.gob.do/'],
  ['Juristeca', 'https://juristeca.edu.do/'],
  ['Decretos de la Presidencia', 'https://presidencia.gob.do/decretos'],
  ['Consultoría Jurídica', 'https://www.consultoria.gov.do/consultas?tab=legislacion'],
  ['Policía Nacional', 'https://www.policianacional.gob.do/'],
] as const;
