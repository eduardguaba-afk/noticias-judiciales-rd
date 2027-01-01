<script lang="ts">
  import { mdiOpenInNew } from '@mdi/js';
  import { palabrasDe, sinTildes } from '../lib/datos';
  import { leer } from '../lib/estado.svelte';
  import { deNorma } from '../lib/expedientes';
  import { aparecer, revelar } from '../lib/movimiento';
  import { FILAS, filtrarPor, paso, ruta } from '../lib/ruta.svelte';
  import { miles, partesNorma } from '../lib/textos';
  import BotonGuardar from '../piezas/BotonGuardar.svelte';
  import Buscador from '../piezas/Buscador.svelte';
  import Esqueleto from '../piezas/Esqueleto.svelte';
  import Icono from '../piezas/Icono.svelte';
  import Marcado from '../piezas/Marcado.svelte';
  import Opciones from '../piezas/Opciones.svelte';
  import Reintento from '../piezas/Reintento.svelte';

  type Norma = { titulo: string; url: string; grupo?: string };
  type Fila = [string, number, string, string?];
  const PRINCIPALES = ['Constitución de la República Dominicana 2024', 'Ley núm. 590-16 ', 'Decreto núm. 20-22 ', 'Ley núm. 74-25,', 'Ley núm. 97-25 ', 'Ley núm. 107-13,', 'Ley núm. 137-11 '];

  let pedido = $state.raw(leer('leyes'));
  const solo = $derived(ruta.ver === 'decretos');
  const norma = ([titulo, , url, grupo]: Fila): Norma => ({ titulo, url, grupo });
  const busca = (xs: Norma[], q: string) => {
    const palabras = palabrasDe(q);
    return xs.filter((x) => palabras.every((p) => sinTildes(x.titulo).includes(p)));
  };
  function cambiar(x: Parameters<typeof filtrarPor>[0]) {
    paso.filas = FILAS;
    filtrarPor(x);
  }
</script>

{#snippet filas(xs: Norma[])}
  <ul class="normas">
    {#each xs as x (x.url + x.titulo)}
      {const p = $derived(partesNorma(x.titulo))}
      <li {@attach revelar}><a href={x.url} target="_blank" rel="noopener"><span class="num"><small>{p.clase || 'Documento'}</small>{#if p.numero}<b><Marcado texto={p.numero} buscado={ruta.q} /></b>{/if}</span><span><Marcado texto={p.texto} buscado={ruta.q} /></span><Icono d={mdiOpenInNew} t={18} /></a><BotonGuardar corto de={() => deNorma(x)} /></li>
    {/each}
  </ul>
{/snippet}

<Opciones junto nombre="Qué normas ver" opciones={[['', 'Todas'], ['decretos', 'Decretos policiales']]} valor={solo ? 'decretos' : ''} alElegir={(ver) => cambiar({ ver })} />
<Buscador pista={solo ? 'Número o tema del decreto' : 'Número o tema de la norma'} valor={ruta.q} alCambiar={(q) => q !== ruta.q && cambiar({ q })} />
{#await pedido}
  <Esqueleto />
{:then j}
  {const policia = $derived((j.policia as Fila[]).map(norma))}
  {const leyes = $derived((j.leyes as Fila[]).map(norma))}
  {const todas = $derived(solo ? policia : [...policia, ...leyes])}
  {const lista = $derived(busca(todas, ruta.q))}
  {const resto = $derived(ruta.q ? lista : leyes)}
  <p class="gris" role="status">{lista.length === 1 ? '1 norma' : `${miles(lista.length)} normas. El texto se abre en la web oficial que lo publica.`}</p>
  <div {@attach (el) => { void ruta.ver; aparecer(el); }}>
  {#if solo}<p class="gris">Los avisos de derogación salen de los propios decretos; confirma siempre la vigencia.</p>{/if}
  {#if solo && !ruta.q}
    {#each new Set(policia.map((x) => x.grupo)) as g (g)}
      <h2>{g}</h2>
      {@render filas(policia.filter((x) => x.grupo === g))}
    {/each}
  {:else}
    {#if !ruta.q}
      <h2>Las más usadas</h2>
      <ul class="tomos">
        {#each PRINCIPALES.flatMap((p) => todas.find((x) => x.titulo.startsWith(p)) ?? []) as x (x.url)}
          {const p = $derived(partesNorma(x.titulo))}
          <li {@attach revelar}><a href={x.url} target="_blank" rel="noopener"><small>{p.clase}</small><b>{p.numero}</b><span class="corto">{p.texto}</span></a></li>
        {/each}
      </ul>
      <h2>Leyes, de la más nueva a la más antigua</h2>
    {/if}
    {@render filas(resto.slice(0, paso.filas))}
    {#if resto.length > paso.filas}
      <div class="vacio"><p class="gris">Mostrando {paso.filas} de {miles(resto.length)}</p><button type="button" class="boton" onclick={() => (paso.filas += 100)}>Ver más</button></div>
    {:else if !lista.length}
      <div class="vacio"><p>Ninguna norma coincide con la búsqueda.</p></div>
    {/if}
  {/if}
  </div>
{:catch}
  <Reintento texto="No se pudo cargar." alPulsar={() => (pedido = leer('leyes'))} />
{/await}
