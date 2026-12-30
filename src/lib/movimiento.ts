const quieto = matchMedia('(prefers-reduced-motion: reduce)');

/**
 * Lo que está más abajo de la pantalla aparece con un desvanecido al llegar a él, una sola vez.
 * Lo que ya se ve al abrir, o queda arriba al volver con «Atrás», no se toca: nada queda oculto si esto falla.
 */
const vistos = new WeakSet<Element>();
const vigia = new IntersectionObserver(
  (entradas) => {
    let turno = 0;
    for (const { target, isIntersecting, boundingClientRect: r } of entradas) {
      const el = target as HTMLElement;
      if (isIntersecting || r.top < 0) {
        if (el.dataset.revela) {
          el.style.setProperty('--i', String(Math.min(turno++, 5)));
          el.dataset.revela = 'ya';
        }
        vigia.unobserve(el);
      } else if (!vistos.has(el)) el.dataset.revela = 'espera';
      vistos.add(el);
    }
  },
  { rootMargin: '0px 0px -6% 0px' },
);
export function revelar(el: HTMLElement) {
  if (quieto.matches) return;
  vigia.observe(el);
  return () => vigia.unobserve(el);
}

/** Desvanecido breve al cambiar de pestaña dentro de una sección. */
export function aparecer(el: HTMLElement) {
  if (!quieto.matches) el.animate([{ opacity: 0, translate: '0 8px' }, {}], { duration: 220, easing: 'cubic-bezier(.2, .8, .2, 1)' });
}
