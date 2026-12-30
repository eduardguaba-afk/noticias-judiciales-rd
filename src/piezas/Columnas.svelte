<script lang="ts">
  import { revelar } from '../lib/movimiento';
  import { mayuscula, mesAno, mesCorto, miles } from '../lib/textos';
  let { titulo, valores }: { titulo: string; valores: [number, number][] } = $props();
  const maximo = $derived(Math.max(1, ...valores.map((v) => v[1])));
</script>

<section class="panel ancho-total" {@attach revelar}>
  <h2>{titulo}</h2>
  <ol class="columnas">
    {#each valores as [ms, n], i (ms)}
      <li title="{mayuscula(mesAno(ms))}: {miles(n)}">
        <b>{miles(n)}</b><i style:height="{(n / maximo) * 180}px" style:--i={i}></i><span><span class="oculto">{mesAno(ms)}</span><span aria-hidden="true">{mesCorto(ms)}</span></span>
      </li>
    {/each}
  </ol>
</section>
