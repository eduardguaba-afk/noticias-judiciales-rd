<script lang="ts">
  import { miles } from '../lib/textos';
  let { titulo, valores, enlace }: { titulo: string; valores: [string, number][]; enlace?: (x: string) => string } = $props();
  const maximo = $derived(Math.max(1, ...valores.map((v) => v[1])));
</script>

<section class="panel barras">
  <h2>{titulo}</h2>
  <ul>
    {#each valores as [nombre, n], i (nombre)}
      <li>
        <svelte:element this={enlace ? 'a' : 'div'} class="fila" href={enlace?.(nombre)}>
          <span>{nombre}</span>
          <span class="carril"><i style:width="{(n / maximo) * 100}%" style:--i={i}></i></span>
          <b>{miles(n)}</b>
        </svelte:element>
      </li>
    {/each}
  </ul>
</section>
