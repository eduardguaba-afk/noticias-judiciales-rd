<script lang="ts">
  import { mdiChevronDown, mdiContentCopy, mdiOpenInNew } from '@mdi/js';
  import { type Ficha, coincidencias } from '../lib/datos';
  import { copiar } from '../lib/estado.svelte';
  import { deFicha } from '../lib/expedientes';
  import { revelar } from '../lib/movimiento';
  import { cita, fechaDe } from '../lib/textos';
  import BotonGuardar from './BotonGuardar.svelte';
  import Hoja from './Hoja.svelte';
  import Icono from './Icono.svelte';
  import Marcado from './Marcado.svelte';
  let { f, buscado }: { f: Ficha; buscado: string } = $props();
  let tocado = $state(false);
  const criterio = $derived(f.tipo === 'jurisprudencia');
  const partes = $derived(!criterio && f.medio !== 'Tribunal Constitucional');
  // Al buscar se muestra el texto entero: así no queda escondido lo que se marcó.
  const forzado = $derived(!!buscado && coincidencias(`${f.resumen} ${f.criterio}`, buscado).length > 0);
  const abierto = $derived(tocado || forzado);
  const largo = $derived((!criterio && !!f.criterio) || f.criterio.length + f.resumen.length > 170);
  const tsa = $derived(f.url.endsWith('consultatsa.poderjudicial.gob.do/'));
</script>

<article class={['decision', { criterio }]} {@attach revelar}>
  <Hoja ms={f.publicada} conDia={f.conDia} />
  <div>
  <h3><Marcado texto={f.titulo} {buscado} /></h3>
  <p class="datos">
    <b>{f.medio}</b>
    {#if !criterio}<span>{f.tema}</span>{/if}
    <span class="fecha">{fechaDe(f)}</span>
    {#if f.detalle}<span><Marcado texto={f.detalle} {buscado} /></span>{/if}
    {#if f.referencia}<span>{criterio ? '' : 'Exp. '}{f.referencia}</span>{/if}
  </p>
  {#if partes}
    {#if f.recurrente || f.recurrido}
      <dl class="partes">
        {#if f.recurrente}<div><dt>Recurrente</dt><dd><Marcado texto={f.recurrente} {buscado} /></dd></div>{/if}
        {#if f.recurrido}<div><dt>Recurrido</dt><dd><Marcado texto={f.recurrido} {buscado} /></dd></div>{/if}
      </dl>
    {/if}
    {#if !f.recurrente && !f.recurrido}<p class="gris">El documento oficial no muestra aquí los nombres de las partes.</p>{/if}
  {/if}
  {#if f.resumen}<p class={{ corto: !abierto }}><Marcado texto={f.resumen} {buscado} /></p>{/if}
  {#if f.criterio && criterio}
    <blockquote class={{ corto: !abierto }}><Marcado texto={f.criterio} {buscado} /></blockquote>
  {:else if f.criterio}
    <div class={['pliegue', { abierto }]} inert={!abierto}><div><p><b>Sumario oficial: </b><Marcado texto={f.criterio} {buscado} /></p></div></div>
  {/if}
  <div class="acciones">
    {#if largo && !forzado}
      <button type="button" aria-expanded={abierto} onclick={() => (tocado = !tocado)}>
        <span class={['giro', { abierto }]}><Icono d={mdiChevronDown} t={18} /></span>
        {abierto ? 'Ver menos' : criterio || !f.criterio ? 'Ver completo' : 'Ver sumario'}
      </button>
    {/if}
    <!-- El TSA no deja abrir sus documentos con un enlace directo: hay que buscarlos por número en su página. -->
    <a href={f.url} target="_blank" rel="noopener" onclick={() => { if (tsa) void copiar(f.titulo.split(' ').at(-1)!, 'Número copiado: pégalo en el buscador del TSA'); }}>
      <Icono d={mdiOpenInNew} t={18} />
      <!-- El boletín trae todas las del mes y en algunos celulares abre en la primera página. -->
      {tsa ? 'Copiar número y buscar en el TSA' : f.url.includes('#page=') ? `Abrir boletín, página ${f.url.split('=').at(-1)}` : 'Abrir sentencia'}
    </a>
    <button type="button" onclick={() => copiar(cita(f), 'Cita copiada')}><Icono d={mdiContentCopy} t={18} />Copiar cita</button>
    <BotonGuardar de={() => deFicha(f)} />
  </div>
  </div>
</article>
