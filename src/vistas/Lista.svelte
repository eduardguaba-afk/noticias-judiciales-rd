<script lang="ts">
  import { mdiBellOutline, mdiBellRing, mdiChevronDown, mdiPoliceBadge } from '@mdi/js';
  import { type Ficha, conteo, filtrar, hoyRD, diaDe } from '../lib/datos';
  import { archivo, datos, guardar, juzgados, libreta } from '../lib/estado.svelte';
  import { type Hecho, agrupar, porImportancia, visibles } from '../lib/hechos';
  import { aparecer } from '../lib/movimiento';
  import { FILAS, filtrarPor, paso, ruta } from '../lib/ruta.svelte';
  import { diaMesAno, mayuscula, mesAno, miles, tituloDia } from '../lib/textos';
  import Buscador from '../piezas/Buscador.svelte';
  import Esqueleto from '../piezas/Esqueleto.svelte';
  import FilaDecision from '../piezas/FilaDecision.svelte';
  import FilaHecho from '../piezas/FilaHecho.svelte';
  import Icono from '../piezas/Icono.svelte';
  import Opciones from '../piezas/Opciones.svelte';
  import Reintento from '../piezas/Reintento.svelte';

  let { vista }: { vista: 'sentencias' | 'policia' | 'jurisprudencia' | 'noticias' } = $props();
  const noticias = $derived(vista === 'noticias');
  const usaArchivo = $derived(vista === 'sentencias' || vista === 'policia');

  $effect(() => {
    if (usaArchivo) void archivo.cargar();
    if (vista === 'sentencias') void juzgados.indice();
    if (noticias && datos.fasePolicia === 'espera') void datos.cargarPolicia();
  });

  const CLASES = [['', 'Todas'], ['policiales', 'Policiales'], ['judiciales', 'Judiciales'], ['director', 'Director de la Policía'], ['importantes', 'Importantes']] as const;
  const TEXTOS = {
    sentencias: ['Nombre de una parte o número', 'Todos los ámbitos', 'Todos los tribunales'],
    policia: ['Buscar en estos resultados', 'Todos los temas', 'Todos los tribunales'],
    jurisprudencia: ['Buscar en los criterios', 'Todas las materias', 'Todas las salas'],
    noticias: ['Buscar en los titulares', 'Todos los temas', 'Todos los medios'],
  } as const;
  const [pista, todosTemas, todosMedios] = $derived(TEXTOS[vista]);
  const nombreTema = $derived({ sentencias: 'Ámbito', policia: 'Tema', jurisprudencia: 'Materia', noticias: 'Tema' }[vista]);
  const nombreMedio = $derived({ sentencias: 'Tribunal', policia: 'Tribunal', jurisprudencia: 'Sala', noticias: 'Medio' }[vista]);
  // En «Importantes» manda el peso del hecho y no la fecha.
  const porPeso = $derived(noticias && ruta.ver === 'importantes');

  const base = $derived.by((): Ficha[] => {
    if (vista === 'jurisprudencia') return datos.criterios;
    if (vista === 'policia') return [...datos.sentencias, ...datos.criterios, ...archivo.fichas].filter((f) => f.policial);
    if (vista === 'sentencias') {
      const todas = datos.sentencias.concat(archivo.fichas);
      const extra = Object.values(juzgados.puestos).flat();
      return extra.length ? extra.concat(todas).sort((a, b) => b.publicada - a.publicada) : todas;
    }
    if (ruta.ver === 'policiales') return datos.noticias.filter((f) => f.policial);
    if (ruta.ver === 'judiciales') return datos.noticias.filter((f) => f.judicial);
    if (ruta.ver === 'director') return datos.noticias.filter((f) => f.sobreDirector);
    return datos.noticias;
  });
  const temas = $derived(conteo(base.map((f) => f.tema)));
  const medios = $derived(conteo(base.map((f) => f.medio)));
  const lista = $derived(filtrar(base, { texto: ruta.q, tema: ruta.tema, medio: ruta.medio, dias: ruta.dias || (porPeso ? 7 : 0), ano: ruta.ano }));

  const todosHechos = $derived(noticias ? agrupar(datos.noticias) : []);
  const hechos = $derived.by((): Hecho[] => {
    if (!noticias) return [];
    const v = visibles(todosHechos, new Set(lista));
    return porPeso ? porImportancia(v) : v;
  });
  const cuantas = $derived(noticias ? hechos.length : lista.length);

  /** Bloques con su título: el día en las noticias; el mes en las decisiones, porque de algunas solo se sabe el mes. */
  function porFecha<T>(xs: T[], fecha: (x: T) => number, titulo: (ms: number) => string) {
    const r: { titulo: string; filas: T[] }[] = [];
    for (const x of xs) {
      const t = titulo(fecha(x));
      if (r.at(-1)?.titulo === t) r.at(-1)!.filas.push(x);
      else r.push({ titulo: t, filas: [x] });
    }
    return r;
  }
  const bloquesNoticias = $derived(porFecha(hechos.slice(0, paso.filas), (h) => diaDe(h.notas[0].publicada), (d) => (porPeso ? '' : tituloDia(d))));
  const bloques = $derived(noticias ? [] : porFecha(lista.slice(0, paso.filas), (f) => f.publicada, (d) => mayuscula(mesAno(d))));

  const total = $derived.by(() => {
    const n = miles(lista.length), uno = lista.length === 1;
    if (porPeso) return `${hechos.length} ${hechos.length === 1 ? 'hecho importante' : 'hechos importantes'}, de mayor a menor peso`;
    if (noticias) return `${n} ${uno ? 'noticia' : 'noticias'}${hechos.length < lista.length ? ` sobre ${miles(hechos.length)} hechos` : ''}`;
    if (vista === 'sentencias') return `${n} ${uno ? 'sentencia' : 'sentencias'}`;
    if (vista === 'jurisprudencia') return `${n} ${uno ? 'criterio' : 'criterios'} de la Suprema Corte de Justicia`;
    return `${n} ${uno ? 'decisión que menciona' : 'decisiones que mencionan'} a la Policía`;
  });

  function cambiar(x: Parameters<typeof filtrarPor>[0]) {
    paso.filas = FILAS;
    filtrarPor(x);
  }
  const limpiar = () => cambiar({ q: '', tema: '', medio: '', dias: 0, ano: 0 });
  const activos = $derived(!!(ruta.q || ruta.tema || ruta.medio || ruta.dias || ruta.ano));
  const anos = $derived([...new Set([new Date(hoyRD()).getUTCFullYear(), ...archivo.anos.map((a) => a[0])])]);

  const siguiendo = $derived(libreta.alertas.some((a) => a[0] === ruta.q));
  function seguir() {
    libreta.alertas = siguiendo
      ? libreta.alertas.filter((a) => a[0] !== ruta.q)
      : [...libreta.alertas, [ruta.q, filtrar(datos.sentencias.concat(archivo.fichas), { texto: ruta.q }).length]];
    guardar();
  }
  const cargando = $derived(datos.fase !== 'listo' || (noticias && ['espera', 'cargando'].includes(datos.fasePolicia)));
</script>

{#if datos.fase === 'fallo'}
  <Reintento texto="No se pudieron cargar los datos. Revisa tu conexión." alPulsar={() => datos.cargar()} />
{:else}
  {#if noticias}
    <Opciones nombre="Qué noticias ver" opciones={CLASES} valor={(CLASES.find((c) => c[0] === ruta.ver) ?? CLASES[0])[0]} alElegir={(ver) => cambiar({ ver, tema: '', medio: '', dias: ver === 'importantes' && ruta.dias === 7 ? 0 : ruta.dias })} />
    {#if datos.fasePolicia === 'fallo'}
      <Reintento texto="No se pudieron cargar las noticias policiales." alPulsar={() => datos.cargarPolicia()} />
    {:else if ruta.ver === 'director' && datos.director}
      {const d = $derived(datos.director)}
      <div class="director">
        <span class="emblema"><Icono d={mdiPoliceBadge} t={34} /></span>
        <p><b>{d.nombre}</b>{d.rango}. Decreto {d.decreto}, desde el {diaMesAno(Date.parse(d.desde))}</p>
        <p class="dias"><b>{Math.round((hoyRD() - Date.parse(d.desde)) / 86_400_000)}</b>días en el cargo</p>
      </div>
    {:else if porPeso}
      <p class="gris">El orden se calcula solo, según el tema y cuántos medios lo publicaron. Puede fallar.</p>
    {/if}
  {/if}

  <Buscador {pista} valor={ruta.q} alCambiar={(q) => q !== ruta.q && cambiar({ q })} />
  <div class={noticias ? 'mesa' : 'mesa con-lado'}>
    <aside aria-label="Filtros">
      <div class="filtros">
        {#if usaArchivo}
          <label><span>Año</span><select class={{ puesto: ruta.ano }} value={String(ruta.ano)} onchange={(e) => cambiar({ ano: +e.currentTarget.value })}>
            <option value="0">Todos los años</option>
            {#each anos as a (a)}<option value={String(a)}>{a}</option>{/each}
          </select></label>
        {:else}
          <label><span>Fecha</span><select class={{ puesto: ruta.dias }} value={String(ruta.dias)} onchange={(e) => cambiar({ dias: +e.currentTarget.value })}>
            <option value="0">{porPeso ? 'Última semana' : 'Cualquier fecha'}</option>
            <option value="1">Hoy</option>
            {#if !porPeso}<option value="7">Últimos 7 días</option>{/if}
            <option value="30">Últimos 30 días</option>
            <option value="90">Últimos 90 días</option>
          </select></label>
        {/if}
        <label><span>{nombreTema}</span><select class={{ puesto: ruta.tema }} value={ruta.tema} onchange={(e) => cambiar({ tema: e.currentTarget.value })}>
          <option value="">{todosTemas}</option>
          {#each temas as [x, n] (x)}<option value={x}>{x} ({miles(n)})</option>{/each}
        </select></label>
        {#if medios.length > 1 || ruta.medio}
          <label><span>{nombreMedio}</span><select class={{ puesto: ruta.medio }} value={ruta.medio} onchange={(e) => cambiar({ medio: e.currentTarget.value })}>
            <option value="">{todosMedios}</option>
            {#each medios as [x, n] (x)}<option value={x}>{x} ({miles(n)})</option>{/each}
          </select></label>
        {/if}
        <span class="acciones">
          {#if vista === 'sentencias' && ruta.q}
            <!-- Sin el archivo completo la cuenta saldría corta y luego daría avisos falsos. -->
            <button type="button" aria-pressed={siguiendo} disabled={!archivo.completo} onclick={seguir}><Icono d={siguiendo ? mdiBellRing : mdiBellOutline} t={20} />{siguiendo ? 'Siguiendo' : 'Seguir'}</button>
          {/if}
          {#if activos}<button type="button" onclick={limpiar}>Quitar filtros</button>{/if}
        </span>
      </div>
      {#if vista === 'sentencias' && juzgados.grupos.length}
        {const puestos = $derived(Object.keys(juzgados.puestos).length)}
        <details class="juzgados">
          <summary><span><b>Añadir juzgados y cortes de apelación</b><small>{puestos ? `${puestos} ${puestos === 1 ? 'grupo añadido' : 'grupos añadidos'}` : 'Elige qué cargar'}</small></span><Icono d={mdiChevronDown} /></summary>
          <p>Los tribunales ocultan aquí los nombres de las personas: busca por número, expediente, juez o tipo de proceso.</p>
          <div class="opciones" role="group" aria-label="Grupos de juzgados">
            {#each juzgados.grupos as g (g.clave)}
              <button type="button" aria-pressed={!!juzgados.puestos[g.clave]} disabled={!!juzgados.trayendo} onclick={() => juzgados.alternar(g)}>{g.nombre} ({miles(g.cantidad)}){juzgados.trayendo === g.clave ? '…' : ''}</button>
            {/each}
          </div>
        </details>
      {/if}
    </aside>
    <div class="resultados" {@attach (el) => { void ruta.ver; aparecer(el); }}>
      {#if cargando}
        <Esqueleto />
      {:else}
        <p class="gris" role="status">{total}</p>
        {#if usaArchivo && !archivo.completo}
          {#if archivo.fallo}
            <Reintento texto="No se pudo cargar todo el archivo." alPulsar={() => archivo.cargar()} />
          {:else}
            <p class="progreso"><progress max={archivo.anos.length || 1} value={archivo.leidos} aria-label="Sentencias cargadas"></progress>Cargando sentencias de {archivo.siguiente ?? 'años anteriores'}…</p>
          {/if}
        {/if}
        {#each bloquesNoticias as b, i (b.titulo)}
          <section class="bloque">
            {#if b.titulo}<h2>{b.titulo}</h2>{/if}
            <div class={['notas', { portada: !i && !ruta.q }]}>
              {#each b.filas as h (h.notas[0].url)}<FilaHecho notas={h.notas} buscado={ruta.q} conFecha={porPeso} />{/each}
            </div>
          </section>
        {/each}
        {#each bloques as b, i (b.titulo + i)}
          <section class="bloque">
            <h2>{b.titulo}</h2>
            {#each b.filas as f, j (f.url + f.titulo + j)}<FilaDecision {f} buscado={ruta.q} />{/each}
          </section>
        {/each}
        {#if !cuantas && !(usaArchivo && !archivo.completo)}
          <div class="vacio"><p>Nada coincide con estos filtros.</p><button type="button" class="boton" onclick={limpiar}>Quitar filtros</button></div>
        {:else if cuantas > paso.filas}
          <div class="vacio"><p class="gris">Mostrando {miles(paso.filas)} de {miles(cuantas)}</p><button type="button" class="boton" onclick={() => (paso.filas += FILAS)}>Ver más</button></div>
        {/if}
      {/if}
    </div>
  </div>
{/if}
