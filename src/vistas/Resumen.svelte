<script lang="ts">
  import { conteo } from '../lib/datos';
  import { datos } from '../lib/estado.svelte';
  import { enlace } from '../lib/ruta.svelte';
  import { mesAno } from '../lib/textos';
  import Barras from '../piezas/Barras.svelte';
  import Esqueleto from '../piezas/Esqueleto.svelte';
  import Reintento from '../piezas/Reintento.svelte';
  $effect(() => {
    if (datos.fasePolicia === 'espera') void datos.cargarPolicia();
  });
  const meses = $derived.by(() => {
    const m = new Map<string, number>();
    for (const f of datos.sentencias.toReversed()) m.set(mesAno(f.publicada), (m.get(mesAno(f.publicada)) ?? 0) + 1);
    return [...m];
  });
</script>

{#if datos.fase === 'fallo'}
  <Reintento texto="No se pudieron cargar los datos." alPulsar={() => datos.cargar()} />
{:else if datos.fase !== 'listo' || ['espera', 'cargando'].includes(datos.fasePolicia)}
  <Esqueleto />
{:else}
  <Barras titulo="Sentencias del Tribunal Constitucional por mes" valores={meses} />
  <Barras titulo="Tipo de proceso ante el Tribunal Constitucional" valores={conteo(datos.sentencias.map((f) => f.detalle))} />
  <Barras titulo="Materias con más criterios de la Suprema Corte" valores={conteo(datos.criterios.map((f) => f.tema)).slice(0, 12)} enlace={(tema) => enlace('jurisprudencia', { tema })} />
  <Barras titulo="Noticias por tema" valores={conteo(datos.noticias.map((f) => f.tema))} enlace={(tema) => enlace('noticias', { tema })} />
  <Barras titulo="Medios con más noticias" valores={conteo(datos.noticias.map((f) => f.medio)).slice(0, 12)} enlace={(medio) => enlace('noticias', { medio })} />
{/if}
