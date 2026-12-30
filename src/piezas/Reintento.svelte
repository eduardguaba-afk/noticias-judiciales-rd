<script lang="ts">
  import { mdiRefresh } from '@mdi/js';
  import Icono from './Icono.svelte';
  let { texto, alPulsar }: { texto: string; alPulsar: () => void } = $props();
</script>

<p class="acciones" role="alert"><button type="button" onclick={alPulsar}><Icono d={mdiRefresh} t={18} />{texto} Reintentar</button></p>
