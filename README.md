# Monitor judicial RD

Sitio web (TypeScript y Svelte) con sentencias, jurisprudencia y noticias judiciales de República Dominicana. No es un sitio oficial.

## De dónde sale cada cosa

- **Sentencias**: lista pública del Tribunal Constitucional (se consulta cada 3 horas).
- **Jurisprudencia**: índice de los PDF «Principales Decisiones» de la Suprema Corte de Justicia, desde 2025. Solo se publica un criterio
  si su texto aparece en la sentencia citada; los que no pasan esa comprobación se omiten.
- **Leyes** y **Cómo fallan**: Juristeca, base oficial de la Escuela Nacional de la Judicatura (ficha y enlace, no el texto).
- **Decretos policiales** (clave `policia` de `leyes.json`): PDF de Presidencia, Interior y Policía, Policía Nacional, COREPOL y SIPEN. Lista hecha a mano, cotejada con cada PDF; no se actualiza sola. La Consultoría Jurídica bloquea las consultas automáticas.
- **Expedientes** y **Mi agenda**: casos con sus sentencias, leyes y notas; audiencias, plazos y alertas. Se guardan solo en el navegador de cada persona.
  En Mi agenda se descarga una copia (JSON) y se carga en otro equipo: se suma a lo que haya, sin borrar. El Word de las citas se arma en `src/lib/expedientes.ts`.
- **Noticias**: Poder Judicial, TSE, ENJ, Ministerio Público, medios dominicanos y Google Noticias.
- **Policía**: todo lo anterior que menciona a la Policía.
- El buscador de sentencias de la Suprema Corte devolvía cero resultados el 28-12-2026. Se consulta en cada vuelta: si vuelve, sus
  sentencias entran solas.

## Usarla en este equipo

```powershell
pip install pymupdf
python recolector/recolectar.py
npm install
npm test          # pruebas de la lógica
npm run check     # revisión de tipos
npm run dev       # abre el sitio y muestra los cambios al guardar
```

## Cómo está hecho (`src/`)

- `lib/`: datos, búsqueda, agrupación de noticias, agenda, direcciones. `vistas/`: una pantalla por sección. `piezas/`: partes comunes. `sitio.css`: colores y diseño.
- `web/`: datos e iconos; se copian tal cual al sitio.
- La búsqueda y los filtros van en la dirección (`#/sentencias?q=...`), así que cualquier resultado se puede compartir.
- Hasta el 29-12-2026 el sitio era Flutter: esa versión quedó en la etiqueta `flutter-final`.

## Publicarla

Repositorio público en GitHub con **Settings > Pages > Source: GitHub Actions**. La tarea se repite cada 40 minutos.

## Archivo de sentencias (`web/datos/archivo/`)

- Un archivo por año, con número, fecha, tribunal, ámbito, partes y enlace. La app los carga al abrir Sentencias o Policía.
- Suprema Corte: boletines judiciales de 1994 a agosto de 2025 (faltan marzo y diciembre de 1997 y mayo de 2013, que el sitio oficial no
  tiene). Desde 2025 la propia Corte oculta parte de los nombres; se respeta.
- Tribunal Superior Administrativo: 1996 a 2024. Los documentos de 2023 y 2024 solo se abren desde su buscador, por número.
- Tribunal Constitucional: 2012 a 2025; las de 2026 en adelante están en `noticias.json`.
- Suprema Corte y TSA recientes que no están en boletines: ficha de la Juristeca, enlace guardado como `@número`.
- Juzgados penales, cortes de apelación y Tierras desde 2024: `web/datos/juristeca/`, un archivo por mes; la app carga solo los grupos que se eligen.
- `recolector/archivo.py` revisa cada 3 horas si hay boletines o sentencias nuevas y añade solo lo que falta.

## Conector para la app de Claude (`conector/`)

`servidor.py` es un conector MCP local (Python, sin dependencias): busca sentencias, leyes, criterios y estadísticas en las fichas ya publicadas y
devuelve número y enlace. No lee el texto completo. Se registra en `claude_desktop_config.json`, sección `mcpServers`. `probar.py` hace consultas reales.

## Noticias policiales

La sección Noticias junta las de este recolector con las que publica
[noticias-policia-rd](https://github.com/eduardguaba-afk/noticias-policia-rd). La app lee ese archivo en vivo, así que
aquel repositorio y su página deben seguir activos. Si no responde, se muestran solo las judiciales y un aviso.
