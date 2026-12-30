<script lang="ts">
  import { palabrasDe, sinTildes } from '../lib/datos';
  import { leer } from '../lib/estado.svelte';
  import { aparecer, revelar } from '../lib/movimiento';
  import { filtrarPor, ruta } from '../lib/ruta.svelte';
  import { miles } from '../lib/textos';
  import Buscador from '../piezas/Buscador.svelte';
  import Esqueleto from '../piezas/Esqueleto.svelte';
  import Marcado from '../piezas/Marcado.svelte';
  import Opciones from '../piezas/Opciones.svelte';
  import Reintento from '../piezas/Reintento.svelte';

  /** [nombre, materia, total, {sentido del fallo: cantidad}] */
  type Fila = [string, string, number, Record<string, number>];
  let pedido = $state.raw(leer('fallos'));
  const jueces = $derived(ruta.ver === 'jueces');
  function busca(xs: Fila[], q: string) {
    const palabras = palabrasDe(q);
    return xs.filter((x) => palabras.every((p) => sinTildes(`${x[0]} ${x[1]}`).includes(p)));
  }
</script>

<Opciones junto nombre="Qué comparar" opciones={[['', 'Salas y tribunales'], ['jueces', 'Jueces ponentes']]} valor={jueces ? 'jueces' : ''} alElegir={(ver) => filtrarPor({ ver })} />
<Buscador pista={jueces ? 'Nombre del juez' : 'Tribunal, sala o materia'} valor={ruta.q} alCambiar={(q) => filtrarPor({ q })} />
{#await pedido}
  <Esqueleto />
{:then j}
  {const lista = $derived(busca(jueces ? j.jueces : j.salas, ruta.q))}
  <p class="gris">{j.nota} Son conteos de decisiones ya publicadas: no predicen cómo se fallará un caso.</p>
  <div class="paneles" {@attach (el) => { void ruta.ver; aparecer(el); }}>
  {#each lista.slice(0, 40) as [nombre, materia, total, sentidos] (nombre + materia)}
    {const mayor = $derived(Object.entries(sentidos).filter(([q]) => q !== 'Otros resultados').sort((a, b) => b[1] - a[1])[0])}
    <section class="panel barras fallo" {@attach revelar}>
      <h2><Marcado texto={nombre} buscado={ruta.q} /></h2>
      <p class="gris">{materia}, {miles(total)} decisiones</p>
      {#if mayor}<p class="destaca"><b>{Math.round((mayor[1] * 100) / total)} %</b>{mayor[0]}, lo más frecuente</p>{/if}
      <ul>
        {#each Object.entries(sentidos) as [que, n], i (que)}
          <li><div class="fila"><span>{que}</span><span class="carril"><i style:width="{(n / total) * 100}%" style:--i={i}></i></span><b>{Math.round((n * 100) / total)} %</b></div></li>
        {/each}
      </ul>
    </section>
  {:else}
    <div class="vacio ancho-total"><p>Nada coincide con la búsqueda.</p></div>
  {/each}
  </div>
  {#if lista.length > 40}<p class="gris">Hay {miles(lista.length - 40)} más. Escribe un nombre para encontrarlos.</p>{/if}
{:catch}
  <Reintento texto="No se pudo cargar." alPulsar={() => (pedido = leer('fallos'))} />
{/await}
