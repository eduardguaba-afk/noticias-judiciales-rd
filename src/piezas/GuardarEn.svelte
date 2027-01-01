<script lang="ts">
  import { crearExpediente, guardando, guardar, libreta } from '../lib/estado.svelte';
  import { type Expediente, claveDe } from '../lib/libreta';

  /** Ventana para elegir en qué expedientes va la decisión o norma. */
  let ventana: HTMLDialogElement;
  let nombre = $state('');
  const clave = $derived(guardando.pieza && claveDe(guardando.pieza));
  const esta = (e: Expediente) => e.piezas.some((p) => claveDe(p) === clave);
  $effect(() => {
    if (!guardando.pieza) return;
    nombre = '';
    ventana.showModal();
  });
  /** Al desmarcar y volver a marcar sin cerrar, la nota que tenía vuelve con ella. */
  const sacadas = new Map<string, Expediente['piezas'][number]>();
  function alternar(e: Expediente) {
    const k = e.id + clave;
    if (esta(e)) {
      sacadas.set(k, e.piezas.find((p) => claveDe(p) === clave)!);
      e.piezas = e.piezas.filter((p) => claveDe(p) !== clave);
    } else e.piezas.push(sacadas.get(k) ?? { ...guardando.pieza! });
    guardar();
  }
  function crear(ev: SubmitEvent) {
    ev.preventDefault();
    if (!nombre.trim()) return;
    alternar(crearExpediente(nombre));
    nombre = '';
  }
</script>

<dialog bind:this={ventana} class="ventana" aria-labelledby="guardar-en" onclose={() => { guardando.pieza = null; sacadas.clear(); }}>
  <h2 id="guardar-en">Guardar en un expediente</h2>
  <p class="que corto dos">{guardando.pieza?.titulo}</p>
  {#if libreta.expedientes.length}
    <ul class="elegir">
      {#each libreta.expedientes as e (e.id)}
        <li><label><input type="checkbox" checked={esta(e)} onchange={() => alternar(e)} /><span>{e.nombre}</span></label></li>
      {/each}
    </ul>
  {/if}
  <form class="nuevo" onsubmit={crear}>
    <label>Expediente nuevo<input type="text" maxlength="120" autocomplete="off" placeholder="Nombre del caso" bind:value={nombre} /></label>
    <button type="submit" class="boton" disabled={!nombre.trim()}>Crear</button>
  </form>
  <div class="fin"><button type="button" class="simple" onclick={() => ventana.close()}>Listo</button></div>
</dialog>
