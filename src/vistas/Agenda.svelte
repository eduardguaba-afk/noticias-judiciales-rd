<script lang="ts">
  import { mdiBellOutline, mdiBellRing, mdiCalendarExport, mdiCalendarText, mdiClose, mdiDownload, mdiPlus, mdiTrashCanOutline, mdiUpload } from '@mdi/js';
  import { slide } from 'svelte/transition';
  import { prefersReducedMotion } from 'svelte/motion';
  import { filtrar } from '../lib/datos';
  import { archivo, avisar, bajar, datos, guardar, libreta } from '../lib/estado.svelte';
  import { type Fecha, enGoogle, falta, hacerCopia, leerCopia, paraCalendario, sumarCopia } from '../lib/libreta';
  import { enlace } from '../lib/ruta.svelte';
  import { diaMesAno, diaSemana, hora, miles } from '../lib/textos';
  import Hoja from '../piezas/Hoja.svelte';
  import Icono from '../piezas/Icono.svelte';
  import Opciones from '../piezas/Opciones.svelte';

  $effect(() => {
    if (libreta.alertas.length) void archivo.cargar();
  });
  const listo = $derived(archivo.completo && datos.fase === 'listo');
  const hay = $derived(new Map(listo ? libreta.alertas.map(([t]) => [t, filtrar(datos.sentencias.concat(archivo.fichas), { texto: t }).length]) : []));
  const suave = $derived({ duration: prefersReducedMotion.current ? 0 : 220 });

  let ventana: HTMLDialogElement, archivoCopia: HTMLInputElement;
  let tipo = $state('Audiencia'), nota = $state(''), dia = $state(''), reloj = $state('09:00');
  function abrir() {
    const h = new Date();
    dia = `${h.getFullYear()}-${String(h.getMonth() + 1).padStart(2, '0')}-${String(h.getDate()).padStart(2, '0')}`;
    [tipo, nota, reloj] = ['Audiencia', '', '09:00'];
    ventana.showModal();
  }
  function anotar(f: Fecha) {
    libreta.fechas.push(f);
    guardar();
  }
  function borrar(f: Fecha) {
    const copia = $state.snapshot(f);
    libreta.fechas = libreta.fechas.filter((x) => x !== f);
    guardar();
    avisar('Fecha borrada', 'Deshacer', () => anotar(copia));
  }
  let calendario: HTMLDialogElement;
  let elegida = $state.raw<Fecha | null>(null);

  const ultimaCopia = () => Number(localStorage.getItem('copia')) || 0;
  let copiada = $state(ultimaCopia());
  const hayAlgo = $derived(libreta.fechas.length + libreta.alertas.length + libreta.expedientes.length > 0);
  function sacarCopia() {
    const h = new Date(Date.now() - 4 * 3_600_000).toISOString().slice(0, 10);
    bajar(`copia-monitor-judicial-${h}.json`, 'application/json', hacerCopia($state.snapshot(libreta)));
    copiada = Date.now();
    try { localStorage.setItem('copia', String(copiada)); } catch { /* solo se pierde el recordatorio */ }
    avisar('Copia descargada');
  }
  async function cargarCopia(campo: HTMLInputElement) {
    const copia = leerCopia((await campo.files?.[0]?.text().catch(() => '')) ?? '');
    campo.value = '';
    if (!copia) return avisar('Ese archivo no es una copia de este sitio.');
    const antes = $state.snapshot(libreta);
    Object.assign(libreta, sumarCopia(antes, copia));
    guardar();
    avisar('Copia cargada y sumada a lo que tenías', 'Deshacer', () => { Object.assign(libreta, antes); guardar(); });
  }
  const larga = (iso: string) => {
    const ms = Date.parse(`${iso}Z`);
    return `${diaSemana(ms)} ${diaMesAno(ms)}, ${hora(ms)}`;
  };
</script>

<div class="libreta">
<section>
<div class="cabeza"><h2>Audiencias y plazos</h2><button type="button" class="boton" onclick={abrir}><Icono d={mdiPlus} t={20} />Añadir audiencia o plazo</button></div>
{#if !libreta.fechas.length}<div class="nada"><Icono d={mdiCalendarText} t={48} /><p>Anota tus audiencias y vencimientos para verlos aquí ordenados.</p></div>{/if}
<ul class="agenda fechas">
  {#each libreta.fechas as f (f)}
    <li transition:slide={suave}>
      <Hoja ms={Date.parse(`${f.cuando}Z`)} />
      <span><b>{f.nota}</b><small>{f.tipo}, {larga(f.cuando)}</small><small class={['falta', { pronto: /^(Hoy|Mañana)/.test(falta(f.cuando)) }]}>{falta(f.cuando)}</small></span>
      <button type="button" class="icono" aria-label="Pasar al calendario: {f.nota}" title="Pasar al calendario" aria-haspopup="dialog" onclick={() => { elegida = f; calendario.showModal(); }}><Icono d={mdiCalendarExport} /></button>
      <button type="button" class="icono" aria-label="Borrar {f.nota}" onclick={() => borrar(f)}><Icono d={mdiTrashCanOutline} /></button>
    </li>
  {/each}
</ul>
</section>
<section class="panel">
<h2>Alertas</h2>
{#if !libreta.alertas.length}
  <p class="gris">En Sentencias, busca un nombre o un tema y toca «Seguir». Aquí verás cuándo aparecen resultados nuevos.</p>
{:else if !listo}
  <p class="gris" role="status">{archivo.fallo ? 'No se pudo cargar el archivo de sentencias. Recarga la página para comprobar si hay novedades.' : 'Buscando novedades…'}</p>
{/if}
<ul class="agenda">
  {#each libreta.alertas as a (a[0])}
    {const ahora = $derived(hay.get(a[0]) ?? a[1])}
    {const nuevas = $derived(ahora - a[1])}
    <li transition:slide={suave}>
      <Icono d={nuevas > 0 ? mdiBellRing : mdiBellOutline} />
      <a href={enlace('sentencias', { q: a[0] })} onclick={() => { if (listo) { a[1] = ahora; guardar(); } }}>
        <b>{a[0]}</b>
        <small class={{ nuevas: nuevas > 0 }}>{nuevas > 0 ? `${miles(nuevas)} ${nuevas === 1 ? 'nueva' : 'nuevas'} desde la última vez` : `${miles(ahora)} resultados, sin novedades`}</small>
      </a>
      <button type="button" class="icono" aria-label="Dejar de seguir {a[0]}" onclick={() => { libreta.alertas = libreta.alertas.filter((x) => x[0] !== a[0]); guardar(); }}><Icono d={mdiClose} /></button>
    </li>
  {/each}
</ul>
</section>
</div>
<section class="panel respaldo">
  <h3>Copia de seguridad</h3>
  <p>Tu agenda, tus alertas y tus expedientes viven solo en este navegador. Si se borran sus datos, se pierden. Guarda una copia de vez en cuando, o cárgala en otro equipo para tener lo mismo allí.</p>
  <p class="gris">{copiada ? `Última copia en este equipo: ${diaMesAno(copiada - 4 * 3_600_000)}.` : 'Todavía no has guardado ninguna copia en este equipo.'} El archivo no lleva clave: guárdalo en un lugar seguro.</p>
  <div class="botones">
    <button type="button" class="boton" disabled={!hayAlgo} onclick={sacarCopia}><Icono d={mdiDownload} t={20} />Guardar copia</button>
    <button type="button" class="boton claro" onclick={() => archivoCopia.click()}><Icono d={mdiUpload} t={20} />Cargar copia</button>
    <input bind:this={archivoCopia} type="file" accept=".json,application/json" hidden aria-label="Archivo de copia" onchange={(x) => cargarCopia(x.currentTarget)} />
  </div>
</section>
<p class="gris chico">La página no envía avisos cuando está cerrada: para eso, pasa cada fecha a tu calendario. Tampoco calcula plazos legales; confirma cada vencimiento.</p>

<dialog bind:this={calendario} class="ventana" aria-labelledby="al-calendario">
  <h2 id="al-calendario">Pasar al calendario</h2>
  {#if elegida}
    {const f = $derived(elegida)}
    <p><b>{f.nota}</b></p>
    <p class="gris">{f.tipo}, {larga(f.cuando)}</p>
    <div class="calendarios">
      <a class="boton" href={enGoogle(f)} target="_blank" rel="noopener" onclick={() => calendario.close()}>Google Calendar</a>
      <button type="button" class="boton claro" onclick={() => { bajar('fecha.ics', 'text/calendar;charset=utf-8', paraCalendario(f)); calendario.close(); }}>iPhone, Outlook u otro</button>
    </div>
    <p class="gris">Google guardará el nombre del caso en tu cuenta y usa los avisos que tengas puestos allí. El archivo para los demás pide avisar un día y una hora antes. Si luego cambias o borras la fecha aquí, hazlo también en tu calendario.</p>
  {/if}
  <div class="fin"><button type="button" class="simple" onclick={() => calendario.close()}>Cancelar</button></div>
</dialog>

<dialog bind:this={ventana} class="ventana" aria-labelledby="nueva">
  <form method="dialog" onsubmit={() => anotar({ tipo, cuando: `${dia}T${reloj}:00.000`, nota: nota.trim() })}>
    <h2 id="nueva">Nueva fecha</h2>
    <Opciones junto nombre="Tipo" opciones={[['Audiencia', 'Audiencia'], ['Plazo', 'Plazo']]} valor={tipo} alElegir={(x) => (tipo = x)} />
    <label>Caso o detalle<input type="text" required pattern=".*\S.*" maxlength="200" bind:value={nota} /></label>
    <div class="par">
      <label>Día<input type="date" required bind:value={dia} /></label>
      <label>Hora<input type="time" required bind:value={reloj} /></label>
    </div>
    <div class="fin"><button type="button" class="simple" onclick={() => ventana.close()}>Cancelar</button><button type="submit" class="boton">Guardar</button></div>
  </form>
</dialog>
