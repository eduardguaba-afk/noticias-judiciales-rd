<script lang="ts">
  import { mesCorto } from '../lib/textos';
  /** Hoja de calendario: día y mes; si el documento solo dice el mes, mes y año. */
  let { ms, conDia = true }: { ms: number; conDia?: boolean } = $props();
  const f = $derived(new Date(ms));
</script>

<span class={['hoja', { mes: !conDia }]} aria-hidden="true">
  <b>{conDia ? f.getUTCDate() : mesCorto(ms)}</b><small>{conDia ? mesCorto(ms) : ''} {f.getUTCFullYear()}</small>
</span>
