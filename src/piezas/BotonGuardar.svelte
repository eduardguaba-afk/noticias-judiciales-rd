<script lang="ts">
  import { mdiFolderCheck, mdiFolderPlusOutline } from '@mdi/js';
  import { estaGuardada, guardando } from '../lib/estado.svelte';
  import type { Pieza } from '../lib/libreta';
  import Icono from './Icono.svelte';
  /** Guarda una decisión o norma en un expediente. `corto`: solo el icono. */
  let { de, corto = false }: { de: () => Pieza; corto?: boolean } = $props();
  const ya = $derived(estaGuardada(de()));
</script>

<button type="button" class={['a-expediente', { icono: corto, ya }]} aria-haspopup="dialog" title={corto ? 'Guardar en un expediente' : undefined}
  aria-label={corto ? `${ya ? 'Guardada en un expediente' : 'Guardar en un expediente'}: ${de().titulo}` : undefined} onclick={() => (guardando.pieza = de())}>
  <Icono d={ya ? mdiFolderCheck : mdiFolderPlusOutline} t={corto ? 22 : 18} />{#if !corto}{ya ? 'Guardada' : 'Guardar'}{/if}
</button>
