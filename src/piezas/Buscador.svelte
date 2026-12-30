<script lang="ts">
  import { untrack } from 'svelte';
  import { mdiClose, mdiMagnify } from '@mdi/js';
  import Icono from './Icono.svelte';
  /** Avisa un instante después de la última letra: buscar en todo el archivo con cada una sería lento. */
  let { pista, valor, alCambiar }: { pista: string; valor: string; alCambiar: (t: string) => void } = $props();
  // svelte-ignore state_referenced_locally
  let texto = $state(valor);
  let espera = 0;
  let campo: HTMLInputElement;
  // Solo cuando el valor cambia desde fuera («Quitar filtros», «Atrás»), nunca mientras se escribe.
  $effect(() => {
    const nuevo = valor;
    untrack(() => {
      if (!espera && nuevo !== texto.trim()) texto = nuevo;
    });
  });
  function escribir(ya = false) {
    clearTimeout(espera);
    const listo = () => {
      espera = 0;
      alCambiar(texto.trim());
    };
    if (ya) listo();
    else espera = window.setTimeout(listo, 200);
  }
</script>

<form class="buscador" role="search" onsubmit={(e) => { e.preventDefault(); escribir(true); campo.blur(); }}>
  <Icono d={mdiMagnify} t={22} />
  <input bind:this={campo} type="search" enterkeyhint="search" autocomplete="off" placeholder={pista} aria-label={pista} bind:value={texto} oninput={() => escribir()} />
  {#if texto}
    <button type="button" class="icono" aria-label="Borrar la búsqueda" onclick={() => { texto = ''; escribir(true); campo.focus(); }}><Icono d={mdiClose} t={20} /></button>
  {/if}
</form>
