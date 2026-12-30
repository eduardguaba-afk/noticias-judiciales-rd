<script lang="ts">
  import { mdiChevronDown, mdiGavel } from '@mdi/js';
  import type { Ficha } from '../lib/datos';
  import { portada } from '../lib/hechos';
  import { revelar } from '../lib/movimiento';
  import { ICONO_TEMA } from '../lib/secciones';
  import { diaMes, hora } from '../lib/textos';
  import Icono from './Icono.svelte';
  import Marcado from './Marcado.svelte';
  let { notas, buscado, conFecha }: { notas: Ficha[]; buscado: string; conFecha: boolean } = $props();
  const n = $derived(portada(notas));
  const otras = $derived(notas.filter((x) => x !== n));
  const medios = $derived(new Set(notas.map((x) => x.medio)).size);
  let abierto = $state(false);
  let sinFoto = $state(false);
  let fotoLista = $state(false);
</script>

<article class="hecho" {@attach revelar}>
  <a class="nota" href={n.url} target="_blank" rel="noopener">
    <span class="foto">
      {#if n.imagen && !sinFoto}
        <img src={n.imagen} alt="" loading="lazy" decoding="async" class={{ lista: fotoLista }} onload={() => (fotoLista = true)} onerror={() => (sinFoto = true)} />
      {:else}
        <Icono d={ICONO_TEMA[n.tema] ?? mdiGavel} t={32} />
      {/if}
    </span>
    <span class="cuerpo">
      <h3><Marcado texto={n.titulo} {buscado} /></h3>
      {#if n.resumen}<p class="corto dos"><Marcado texto={n.resumen} {buscado} /></p>{/if}
      <p class="datos"><b>{n.medio}</b><span>{conFecha ? diaMes(n.publicada) : hora(n.publicada)}</span><span>{n.tema}</span></p>
    </span>
  </a>
  {#if otras.length}
    <div class="acciones">
      <button type="button" aria-expanded={abierto} onclick={() => (abierto = !abierto)}>
        <span class={['giro', { abierto }]}><Icono d={mdiChevronDown} t={18} /></span>
        {abierto ? 'Ocultar las demás notas' : `${otras.length} ${otras.length === 1 ? 'nota más' : 'notas más'}${medios > 1 ? `, ${medios} medios en total` : ''}`}
      </button>
    </div>
    <div class={['pliegue', { abierto }]} inert={!abierto}>
      <ul class="otras">
        {#each otras as o (o.url)}
          <li><a href={o.url} target="_blank" rel="noopener"><Marcado texto={o.titulo} {buscado} /><small>{o.medio}, {diaMes(o.publicada)}</small></a></li>
        {/each}
      </ul>
    </div>
  {/if}
</article>
