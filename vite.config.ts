import { svelte } from '@sveltejs/vite-plugin-svelte';
import { defineConfig } from 'vitest/config';

export default defineConfig({
  base: './',
  publicDir: 'web', // datos, iconos y manifiesto se copian tal cual
  build: { outDir: 'build/web', emptyOutDir: true, target: 'es2022' },
  // Huella del código publicado; vacía al probar en este equipo.
  define: { __VERSION__: JSON.stringify(process.env.VERSION ?? '') },
  plugins: [svelte()],
  test: { include: ['pruebas/**/*.test.ts'] },
});
