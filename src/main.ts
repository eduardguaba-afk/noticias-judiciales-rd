import '@fontsource-variable/roboto/wght.css';
import '@fontsource-variable/source-serif-4/wght.css';
import { mount } from 'svelte';
import App from './App.svelte';
import './sitio.css';

const target = document.getElementById('sitio')!;
target.replaceChildren(); // quita la cabecera provisional
mount(App, { target });
