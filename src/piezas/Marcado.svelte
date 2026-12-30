<script lang="ts">
  import { coincidencias } from '../lib/datos';
  let { texto, buscado = '' }: { texto: string; buscado?: string } = $props();
  const partes = $derived.by(() => {
    const r: { t: string; si: boolean }[] = [];
    let i = 0;
    for (const [a, b] of coincidencias(texto, buscado)) {
      r.push({ t: texto.slice(i, a), si: false }, { t: texto.slice(a, b), si: true });
      i = b;
    }
    r.push({ t: texto.slice(i), si: false });
    return r;
  });
</script>

{#each partes as p, i (i)}{#if p.si}<mark>{p.t}</mark>{:else}{p.t}{/if}{/each}
