// Service worker de transición de https://thoraal.github.io/ (FASE 05, preparado; NO publicado).
//
// Propósito único: retirar, de forma ordenada, el registro de service worker anterior que controla
// la raíz del origen, para que el navegador vuelva a pedir las páginas a la red y muestre el sitio
// publicado. Se publica en /sw.js solo con autorización expresa y en coordinación previa.
//
// Lo que hace:
// - Al instalarse NO llama a skipWaiting(): queda en espera. Se activa cuando una página abierta lo
//   pide (mensaje 'SKIP_WAITING', el mismo que usan las versiones anteriores en su «momento
//   seguro», después de guardar su estado) o cuando ya no queda ninguna pestaña controlada.
// - Al activarse, se da de baja (registration.unregister()). Las pestañas que sigan abiertas no se
//   recargan desde aquí; la siguiente navegación o recarga ya va a la red.
// - No tiene manejador de fetch: desde que se activa, todas las peticiones van a la red.
//
// Lo que NO hace, por diseño:
// - No borra IndexedDB, localStorage, sessionStorage ni Cache Storage (incluidos los historiales
//   guardados). No usa Clear-Site-Data.
// - No llama a clients.claim(), no navega ni recarga pestañas, no muestra bloqueos ni avisos.
// - No registra ningún service worker nuevo ni instala una aplicación (PWA).
'use strict';

self.addEventListener('install', () => {
  // Sin skipWaiting(): una versión anterior abierta decide su propio momento seguro.
});

self.addEventListener('message', evento => {
  if (evento.data === 'SKIP_WAITING') self.skipWaiting();
});

self.addEventListener('activate', evento => {
  evento.waitUntil(self.registration.unregister());
});
