<script lang="ts">
  import { DIA, conteo, hoyRD } from '../lib/datos';
  import { archivo, datos } from '../lib/estado.svelte';
  import { enlace } from '../lib/ruta.svelte';
  import { miles } from '../lib/textos';
  import Barras from '../piezas/Barras.svelte';
  import Columnas from '../piezas/Columnas.svelte';
  import Esqueleto from '../piezas/Esqueleto.svelte';
  import Reintento from '../piezas/Reintento.svelte';
  $effect(() => {
    if (datos.fasePolicia === 'espera') void datos.cargarPolicia();
  });
  const meses = $derived.by(() => {
    const m = new Map<number, number>();
    for (const f of datos.sentencias) {
      const d = new Date(f.publicada), mes = Date.UTC(d.getUTCFullYear(), d.getUTCMonth());
      m.set(mes, (m.get(mes) ?? 0) + 1);
    }
    return [...m].sort((a, b) => a[0] - b[0]).slice(-12);
  });
  archivo.indice().catch(() => {});
  const semana = $derived(datos.noticias.filter((f) => f.publicada >= hoyRD() - 6 * DIA));
  const cifras = $derived([
    [archivo.total ? miles(datos.sentencias.length + archivo.total) : '…', 'sentencias en el archivo'],
    [miles(datos.criterios.length), 'criterios de la Suprema Corte'],
    [miles(semana.length), 'noticias en los últimos 7 días'],
    [miles(semana.filter((f) => f.policial).length), 'de ellas, policiales'],
  ]);
</script>

{#if datos.fase === 'fallo'}
  <Reintento texto="No se pudieron cargar los datos." alPulsar={() => datos.cargar()} />
{:else if datos.fase !== 'listo' || ['espera', 'cargando'].includes(datos.fasePolicia)}
  <Esqueleto />
{:else}
  <dl class="tablero">{#each cifras as [n, que] (que)}<div><dt>{que}</dt><dd>{n}</dd></div>{/each}</dl>
  <div class="paneles">
  <Columnas titulo="Sentencias del Tribunal Constitucional por mes" valores={meses} />
  <Barras titulo="Tipo de proceso ante el Tribunal Constitucional" valores={conteo(datos.sentencias.map((f) => f.detalle))} />
  <Barras titulo="Materias con más criterios de la Suprema Corte" valores={conteo(datos.criterios.map((f) => f.tema)).slice(0, 8)} enlace={(tema) => enlace('jurisprudencia', { tema })} />
  <Barras titulo="Noticias por tema" valores={conteo(datos.noticias.map((f) => f.tema)).slice(0, 10)} enlace={(tema) => enlace('noticias', { tema })} />
  <Barras titulo="Medios con más noticias" valores={conteo(datos.noticias.map((f) => f.medio)).slice(0, 10)} enlace={(medio) => enlace('noticias', { medio })} />
  </div>
{/if}
