<script lang="ts">
  import { mdiMagnify } from '@mdi/js';
  import { Tween, prefersReducedMotion } from 'svelte/motion';
  import { cubicOut } from 'svelte/easing';
  import { pideLey } from '../lib/datos';
  import { archivo, datos, leer } from '../lib/estado.svelte';
  import { enlace, ir } from '../lib/ruta.svelte';
  import { SECCIONES } from '../lib/secciones';
  import { diaMes, miles } from '../lib/textos';
  import Esqueleto from '../piezas/Esqueleto.svelte';
  import Icono from '../piezas/Icono.svelte';
  import Reintento from '../piezas/Reintento.svelte';

  let texto = $state('');
  let normas = $state(0);
  leer('leyes').then((j) => (normas = j.leyes.length + j.policia.length), () => {});
  archivo.indice().catch(() => {});

  const buscar = (q: string) => q.trim() && ir(pideLey(q) ? 'leyes' : 'sentencias', { q: q.trim() });
  // Las cifras suben juntas cuando ya se conocen todas.
  const listas = $derived(datos.fase === 'listo' && archivo.total > 0 && normas > 0);
  const sube = Tween.of(() => (listas ? 1 : 0), { duration: prefersReducedMotion.current ? 0 : 800, easing: cubicOut });
  const cifras = $derived([
    [datos.sentencias.length + archivo.total, 'sentencias'],
    [normas, 'leyes y normas'],
    [datos.criterios.length, 'criterios'],
  ] as const);
</script>

<header class="entrada">
  <div class="ancho">
    <h1 tabindex="-1">Encuentra la sentencia que tu caso necesita</h1>
    <p>Decisiones de los tribunales dominicanos y leyes, con el enlace al documento oficial.</p>
    <form role="search" onsubmit={(e) => { e.preventDefault(); buscar(texto); }}>
      <input type="search" enterkeyhint="search" autocomplete="off" aria-label="Nombre de una parte, número de sentencia o ley" placeholder="Nombre, sentencia o ley" bind:value={texto} />
      <button type="submit" aria-label="Buscar"><Icono d={mdiMagnify} /></button>
    </form>
    <p class="ejemplos">
      {#each ['Policía Nacional', 'amparo', 'Ley 590-16'] as x (x)}<a href={enlace(pideLey(x) ? 'leyes' : 'sentencias', { q: x })}>{x}</a>{/each}
    </p>
  </div>
</header>
<div class="ancho">
  <dl class="cifras">
    {#each cifras as [n, que] (que)}
      <div>
        <dt>{que}</dt>
        <dd aria-label={miles(n)}>{listas ? miles(Math.round(n * sube.current)) : '\u00a0'}</dd>
      </div>
    {/each}
  </dl>

  <h2 id="que">Qué puedes hacer</h2>
  <ul class="tarjetas" aria-labelledby="que">
    {#each SECCIONES.slice(1) as s, i (s.id)}
      <li style:--i={i}>
        <a href={enlace(s.id)}><span class="redondo"><Icono d={s.icono} t={28} /></span><span><b>{s.titulo}</b><small>{s.para}</small></span></a>
      </li>
    {/each}
  </ul>

  <div class="dos-columnas">
    <section>
      <h2>Últimas del Tribunal Constitucional</h2>
      {#if datos.fase === 'fallo'}
        <Reintento texto="No se pudieron cargar los datos." alPulsar={() => datos.cargar()} />
      {:else if datos.fase !== 'listo'}
        <Esqueleto />
      {:else}
        <ul class="ultimas">
          {#each datos.sentencias.slice(0, 6) as f (f.url + f.titulo)}
            <li><a href={f.url} target="_blank" rel="noopener"><span><b>{f.titulo}</b> <small>{diaMes(f.publicada)}</small></span><span class="corto dos">{f.resumen}</span></a></li>
          {/each}
        </ul>
      {/if}
    </section>
    <section class="prosa">
      <h2>De dónde sale</h2>
      <p>Suprema Corte de Justicia, Tribunal Constitucional, Tribunal Superior Administrativo y Juristeca, la base de la Escuela Nacional de la Judicatura. Los resultados abren el documento oficial; algunos del Tribunal Superior Administrativo abren su buscador, donde se escribe el número.</p>
      <p>Desde 2019 muchas decisiones se publican sin los nombres de las partes. Si no aparece un nombre, busca por número o expediente.</p>
      <h2>Sobre esta página</h2>
      <p>Reúne en un solo lugar sentencias, leyes, decretos policiales y noticias, para el trabajo diario del Departamento de Litigación y Defensoría Policial.</p>
      <p>Las noticias se revisan cada 40 minutos. La lista de leyes y decretos se actualiza a mano.</p>
      <p>Es gratis y no pide registrarse. Lo que anotas en Mi agenda se queda en tu dispositivo.</p>
    </section>
  </div>
</div>
