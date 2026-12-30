<script lang="ts" generics="T extends string">
  /** Botones de los que solo uno queda elegido. */
  let { nombre, opciones, valor, alElegir, junto = false }: {
    nombre: string; opciones: readonly (readonly [T, string])[]; valor: T; alElegir: (x: T) => void; junto?: boolean;
  } = $props();
</script>

<div class={['opciones', { junto }]} role="group" aria-label={nombre}>
  {#each opciones as [id, texto] (id)}
    <button type="button" aria-pressed={id === valor} onclick={() => alElegir(id)}>{texto}</button>
  {/each}
</div>
