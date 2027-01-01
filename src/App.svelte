<script lang="ts">
  import { mdiArrowUp, mdiCalendarText, mdiClose, mdiFolderOutline, mdiMagnify, mdiMenu, mdiRefresh, mdiScaleBalance } from '@mdi/js';
  import { fade, fly } from 'svelte/transition';
  import { prefersReducedMotion } from 'svelte/motion';
  import { archivo, aviso, datos, versionNueva } from './lib/estado.svelte';
  import { buscar, enlace, ruta, vigilarRuta } from './lib/ruta.svelte';
  import { DEPARTAMENTO, FUENTES, SECCIONES, SITIO } from './lib/secciones';
  import { diaMes, hora } from './lib/textos';
  import GuardarEn from './piezas/GuardarEn.svelte';
  import Icono from './piezas/Icono.svelte';
  import Agenda from './vistas/Agenda.svelte';
  import Expedientes from './vistas/Expedientes.svelte';
  import Fallos from './vistas/Fallos.svelte';
  import Leyes from './vistas/Leyes.svelte';
  import Lista from './vistas/Lista.svelte';
  import Portada from './vistas/Portada.svelte';
  import Resumen from './vistas/Resumen.svelte';

  const s = $derived(SECCIONES.find((x) => x.id === ruta.vista)!);
  let menu: HTMLDialogElement;
  let y = $state(0);
  let texto = $state('');
  const ms = $derived(prefersReducedMotion.current ? 0 : 200);

  vigilarRuta();
  void datos.cargar();
  void versionNueva();
  $effect(() => {
    let ultima = Date.now();
    const renovar = () => {
      ultima = Date.now();
      datos.renovar();
    };
    const reloj = setInterval(renovar, 5 * 60_000);
    // Al volver a la página después de un rato, trae lo último.
    const volver = () => document.visibilityState === 'visible' && Date.now() - ultima > 2 * 60_000 && renovar();
    document.addEventListener('visibilitychange', volver);
    return () => {
      clearInterval(reloj);
      document.removeEventListener('visibilitychange', volver);
    };
  });
  function recargar() {
    datos.renovar();
    if (archivo.fallo) void archivo.cargar();
  }
</script>

<svelte:window bind:scrollY={y} />
<svelte:head><title>{ruta.vista === 'inicio' ? SITIO : `${s.titulo} | ${SITIO}`}</title></svelte:head>

{#snippet enlaces(secciones: readonly (typeof SECCIONES)[number][], iconos = false, alPulsar?: () => void)}
  {#each secciones as x (x.id)}<li><a href={enlace(x.id)} aria-current={x.id === ruta.vista ? 'page' : undefined} onclick={alPulsar}>{#if iconos}<Icono d={x.icono} t={20} />{/if}{x.menu}</a></li>{/each}
{/snippet}

<button type="button" class="saltar" onclick={() => document.querySelector<HTMLElement>('main h1')?.focus()}>Saltar al contenido</button>
<div class={['barra', { sombra: y > 4 }]}>
  <div class="ancho arriba">
    <a class="marca" href={enlace('inicio')}><span class="emblema"><Icono d={mdiScaleBalance} t={26} /></span><span>{DEPARTAMENTO}<small>{SITIO}</small></span></a>
    {#if !['inicio', 'sentencias', 'leyes'].includes(ruta.vista)}
      <form class="buscador" role="search" onsubmit={(e) => { e.preventDefault(); buscar(texto); texto = ''; }}>
        <Icono d={mdiMagnify} t={20} /><input type="search" enterkeyhint="search" autocomplete="off" aria-label="Buscar en todo el sitio" placeholder="Nombre, sentencia o ley" bind:value={texto} />
      </form>
    {/if}
    <a class="agendar" href={enlace('expedientes')} aria-current={ruta.vista === 'expedientes' ? 'page' : undefined}><Icono d={mdiFolderOutline} t={20} />Expedientes</a>
    <a class="agendar" href={enlace('agenda')} aria-current={ruta.vista === 'agenda' ? 'page' : undefined}><Icono d={mdiCalendarText} t={20} />Mi agenda</a>
    <button type="button" class="icono abre-menu" aria-label="Menú" aria-haspopup="dialog" onclick={() => menu.showModal()}><Icono d={mdiMenu} t={28} /></button>
  </div>
  <div class="menu"><nav class="ancho" aria-label="Secciones"><ul>{@render enlaces(SECCIONES.filter((x) => x.id !== 'agenda' && x.id !== 'expedientes'), true)}</ul></nav></div>
</div>
<!-- Tocar fuera del menú lo cierra; con el teclado se cierra con Escape. -->
<!-- svelte-ignore a11y_click_events_have_key_events, a11y_no_noninteractive_element_interactions -->
<dialog bind:this={menu} class="lateral" aria-label="Menú" onclick={(e) => e.target === menu && menu.close()}>
  <div>
    <button type="button" class="icono" aria-label="Cerrar el menú" onclick={() => menu.close()}><Icono d={mdiClose} /></button>
    <nav aria-label="Secciones"><ul>{@render enlaces(SECCIONES, true, () => menu.close())}</ul></nav>
  </div>
</dialog>

<main>
  {#if ruta.vista === 'inicio'}
    <Portada />
  {:else}
    <header class="titulo">
      <div class="ancho">
        <div>
          <h1 tabindex="-1">{s.titulo}</h1>
          <p>{s.para}</p>
          <p class="gris">{datos.actualizado ? `Actualizado el ${diaMes(datos.actualizado)}, ${hora(datos.actualizado)}` : '\u00a0'}<button type="button" class="icono" aria-label="Volver a cargar" title="Volver a cargar" onclick={recargar}><Icono d={mdiRefresh} t={20} /></button></p>
        </div>
        <span class="sello"><Icono d={s.icono} t={190} /></span>
      </div>
    </header>
    <div class="ancho">
      {#if ruta.vista === 'leyes'}<Leyes />
      {:else if ruta.vista === 'fallos'}<Fallos />
      {:else if ruta.vista === 'expedientes'}<Expedientes />
      {:else if ruta.vista === 'agenda'}<Agenda />
      {:else if ruta.vista === 'resumen'}<Resumen />
      {:else}{#key ruta.vista}<Lista vista={ruta.vista} />{/key}{/if}
    </div>
  {/if}
</main>

<GuardarEn />

<footer>
  <div class="ancho">
    <section>
      <h2><span class="emblema"><Icono d={mdiScaleBalance} t={24} /></span>{SITIO}</h2>
      <p>Recopilación automática. No es un sitio oficial del Poder Judicial, del Tribunal Constitucional ni de la Policía Nacional.</p>
      <p>Lee siempre el documento completo antes de citarlo y confirma si la norma sigue vigente. Los nombres aparecen como los publicó cada tribunal.</p>
      <p>Los titulares y las fotos pertenecen a cada medio. Una noticia sobre un arresto o una acusación no prueba culpabilidad.</p>
    </section>
    <nav aria-labelledby="pie-secciones"><h3 id="pie-secciones">Secciones</h3><ul>{@render enlaces(SECCIONES)}</ul></nav>
    <nav aria-labelledby="pie-fuentes"><h3 id="pie-fuentes">Fuentes oficiales</h3><ul>{#each FUENTES as [n, u] (u)}<li><a href={u} target="_blank" rel="noopener">{n}</a></li>{/each}</ul></nav>
  </div>
</footer>

{#if y > 900}
  <button type="button" class="subir" aria-label="Volver arriba" transition:fade={{ duration: ms }} onclick={() => scrollTo({ top: 0, behavior: ms ? 'smooth' : 'instant' })}><Icono d={mdiArrowUp} /></button>
{/if}
<div class="aviso" role="status">
  {#if aviso.texto}
    <p transition:fly={{ y: 24, duration: ms }}>{aviso.texto}{#if aviso.accion}<button type="button" onclick={() => { aviso.alPulsar(); aviso.texto = ''; }}>{aviso.accion}</button>{/if}</p>
  {/if}
</div>
