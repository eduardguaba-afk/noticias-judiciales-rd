<script lang="ts">
  import { mdiArrowLeft, mdiContentCopy, mdiFileWordOutline, mdiFolderOutline, mdiOpenInNew, mdiPencilOutline, mdiPlus, mdiPrinterOutline, mdiTrashCanOutline } from '@mdi/js';
  import { tick } from 'svelte';
  import { hoyRD } from '../lib/datos';
  import { avisar, bajar, copiar, crearExpediente, guardar, libreta } from '../lib/estado.svelte';
  import { enTexto, enWord, porGrupos } from '../lib/expedientes';
  import { type Expediente, type Pieza, claveDe } from '../lib/libreta';
  import { enlace, ir, ruta } from '../lib/ruta.svelte';
  import { SITIO } from '../lib/secciones';
  import { diaMesAno } from '../lib/textos';
  import Icono from '../piezas/Icono.svelte';

  const e = $derived(libreta.expedientes.find((x) => x.id === ruta.ver));
  const grupos = $derived(e ? porGrupos(e.piezas) : []);
  const cuantas = (x: Expediente) =>
    x.piezas.length ? porGrupos(x.piezas).map((g) => `${g.nombre}: ${g.piezas.length}`).join(' · ') : 'Vacío';

  let conNotas = $state(false);
  let ventana: HTMLDialogElement;
  let nombre = $state('');
  let cambiando = $state(false);
  function pedirNombre(actual = '') {
    cambiando = !!actual;
    nombre = actual;
    ventana.showModal();
  }
  function ponerNombre() {
    if (cambiando && e) {
      e.nombre = nombre.trim();
      guardar();
    } else ir('expedientes', { ver: crearExpediente(nombre).id });
  }
  function borrar(x: Expediente) {
    const copia = $state.snapshot(x), lugar = libreta.expedientes.indexOf(x);
    ir('expedientes');
    libreta.expedientes = libreta.expedientes.filter((y) => y !== x);
    guardar();
    avisar('Expediente borrado', 'Deshacer', () => { libreta.expedientes.splice(lugar, 0, copia); guardar(); });
  }
  function quitar(x: Expediente, p: Pieza) {
    const copia = $state.snapshot(p), lugar = x.piezas.indexOf(p), id = x.id;
    x.piezas = x.piezas.filter((y) => y !== p);
    guardar();
    avisar('Quitada del expediente', 'Deshacer', () => { libreta.expedientes.find((y) => y.id === id)?.piezas.splice(lugar, 0, copia); guardar(); });
  }
  const archivo = (x: Expediente) => x.nombre.replace(/[\\/:*?"<>|.]+/g, ' ').trim() || 'expediente';
  const word = (x: Expediente) =>
    bajar(`${archivo(x)}.docx`, 'application/vnd.openxmlformats-officedocument.wordprocessingml.document', enWord(x, conNotas, hoyRD()));
  async function imprimir(x: Expediente) {
    await tick();
    const antes = document.title;
    addEventListener('afterprint', () => (document.title = antes), { once: true });
    document.title = archivo(x); // es el nombre que propone el PDF
    print();
  }
</script>

{#if ruta.ver && !e}
  <div class="vacio"><p>Ese expediente no está guardado en este dispositivo.</p><a class="boton" href={enlace('expedientes')}>Ver mis expedientes</a></div>
{:else if e}
  <div class="expediente">
    <a class="mas" href={enlace('expedientes')}><Icono d={mdiArrowLeft} t={18} />Todos los expedientes</a>
    <div class="cabeza"><h2>{e.nombre}</h2>
      <div class="acciones">
        <button type="button" onclick={() => pedirNombre(e.nombre)}><Icono d={mdiPencilOutline} t={18} />Cambiar nombre</button>
        <button type="button" onclick={() => borrar(e)}><Icono d={mdiTrashCanOutline} t={18} />Borrar</button>
      </div>
    </div>
    <div class="con-salida">
      <div>
        {#each grupos as g (g.nombre)}
          <h3>{g.nombre}</h3>
          <ul class="piezas">
            {#each g.piezas as p (claveDe(p))}
              <li>
                <div>
                  <a href={p.url} target="_blank" rel="noopener"><b>{p.titulo}</b> <Icono d={mdiOpenInNew} t={16} /></a>
                  {#if p.dato}<small>{p.dato}</small>{/if}
                  <textarea rows="2" aria-label="Nota sobre {p.titulo}" placeholder="Para qué te sirve" value={p.nota} oninput={(x) => { p.nota = x.currentTarget.value; guardar(); }}></textarea>
                </div>
                <div class="lado">
                  <button type="button" class="icono" aria-label="Copiar cita de {p.titulo}" title="Copiar cita" onclick={() => copiar(`${p.cita} ${p.url}`, 'Cita copiada')}><Icono d={mdiContentCopy} t={20} /></button>
                  <button type="button" class="icono" aria-label="Quitar {p.titulo}" title="Quitar" onclick={() => quitar(e, p)}><Icono d={mdiTrashCanOutline} t={20} /></button>
                </div>
              </li>
            {/each}
          </ul>
        {:else}
          <div class="nada"><Icono d={mdiFolderOutline} t={48} /><p>Busca una sentencia, un criterio o una ley y toca «Guardar» para añadirla aquí.</p>
            <div class="acciones"><a href={enlace('sentencias')}>Buscar sentencias</a><a href={enlace('leyes')}>Buscar leyes</a></div></div>
        {/each}
      </div>
      <aside>
        <label class="nota-caso">Notas del caso<textarea rows="6" placeholder="Hechos, estrategia, pendientes…" value={e.nota} oninput={(x) => { e.nota = x.currentTarget.value; guardar(); }}></textarea></label>
        <div class="panel">
          <h3>Sacar las citas</h3>
          <label class="marcar"><input type="checkbox" bind:checked={conNotas} />Incluir mis notas</label>
          <button type="button" class="boton" disabled={!e.piezas.length} onclick={() => word(e)}><Icono d={mdiFileWordOutline} t={20} />Descargar en Word</button>
          <button type="button" class="boton claro" disabled={!e.piezas.length} onclick={() => imprimir(e)}><Icono d={mdiPrinterOutline} t={20} />Imprimir o PDF</button>
          <button type="button" class="simple" disabled={!e.piezas.length} onclick={() => copiar(enTexto(e), 'Citas copiadas')}><Icono d={mdiContentCopy} t={18} />Copiar todas las citas</button>
        </div>
      </aside>
    </div>
  </div>
  <!-- Solo aparece en el papel o el PDF. -->
  <div class="impreso">
    <h1>{e.nombre}</h1>
    <p>Citas reunidas el {diaMesAno(hoyRD())}</p>
    {#if conNotas && e.nota.trim()}<h2>Notas del caso</h2><p class="escrito">{e.nota.trim()}</p>{/if}
    {#each grupos as g (g.nombre)}
      <h2>{g.nombre}</h2>
      <ol>{#each g.piezas as p (claveDe(p))}<li>{p.cita}<br /><a href={p.url}>{p.url}</a>{#if conNotas && p.nota.trim()}<p class="escrito"><b>Nota:</b> {p.nota.trim()}</p>{/if}</li>{/each}</ol>
    {/each}
  </div>
{:else}
  <div class="cabeza cabeza-boton"><h2>{libreta.expedientes.length ? 'Tus casos' : 'Empieza con un caso'}</h2><button type="button" class="boton" onclick={() => pedirNombre()}><Icono d={mdiPlus} t={20} />Expediente nuevo</button></div>
  {#if libreta.expedientes.length}
    <ul class="carpetas">
      {#each libreta.expedientes as x (x.id)}
        <li><a href={enlace('expedientes', { ver: x.id })}><Icono d={mdiFolderOutline} t={28} /><b>{x.nombre}</b><small>{cuantas(x)}</small></a></li>
      {/each}
    </ul>
  {:else}
    <div class="nada"><Icono d={mdiFolderOutline} t={48} /><p>Reúne en una carpeta las sentencias y leyes de cada caso, con tus notas, y saca la lista de citas en Word o PDF.</p></div>
  {/if}
  <p class="gris chico">Tus expedientes se guardan solo en este dispositivo; {SITIO} no los recibe. Cualquiera que use este navegador puede verlos. Para no perderlos, guarda una copia en <a class="subrayado" href={enlace('agenda')}>Mi agenda</a>.</p>
{/if}

<dialog bind:this={ventana} class="ventana" aria-labelledby="nombre-caso">
  <form method="dialog" onsubmit={ponerNombre}>
    <h2 id="nombre-caso">{cambiando ? 'Cambiar nombre' : 'Expediente nuevo'}</h2>
    <label>Nombre del caso<input type="text" required pattern=".*\S.*" maxlength="120" autocomplete="off" bind:value={nombre} /></label>
    <div class="fin"><button type="button" class="simple" onclick={() => ventana.close()}>Cancelar</button><button type="submit" class="boton">Guardar</button></div>
  </form>
</dialog>
