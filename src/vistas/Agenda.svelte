<script lang="ts">
  import { mdiBellOutline, mdiBellRing, mdiCalendarText, mdiClose, mdiPlus, mdiTrashCanOutline } from '@mdi/js';
  import { slide } from 'svelte/transition';
  import { prefersReducedMotion } from 'svelte/motion';
  import { filtrar } from '../lib/datos';
  import { archivo, avisar, datos, guardar, libreta } from '../lib/estado.svelte';
  import { type Fecha, falta } from '../lib/libreta';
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

  let ventana: HTMLDialogElement;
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
<p class="gris chico">La agenda y las alertas se guardan solo en este dispositivo: si borras los datos del navegador, se pierden. La página no envía avisos cuando está cerrada ni calcula plazos legales; confirma cada vencimiento.</p>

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
