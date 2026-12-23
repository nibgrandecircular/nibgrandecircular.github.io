/* Recebe as notificações do Escalas NIBGC. Não guarda páginas, para o app abrir sempre na versão nova. */
self.addEventListener('install', () => self.skipWaiting());
self.addEventListener('activate', e => e.waitUntil(self.clients.claim()));
self.addEventListener('push', e => {
  let d = {}; try { d = e.data.json(); } catch { }
  e.waitUntil(self.registration.showNotification(d.titulo || 'Escalas NIBGC', { body: d.corpo || 'Abra o app para ver.', tag: d.marca || 'escalas', renotify: true, icon: 'icone-192.png', badge: 'icone-192.png', lang: 'pt-BR' }));
});
self.addEventListener('notificationclick', e => {
  e.notification.close();
  e.waitUntil(self.clients.matchAll({ type: 'window', includeUncontrolled: true }).then(l => { const c = l.find(x => x.url.startsWith(self.registration.scope)); return c ? c.focus() : self.clients.openWindow(self.registration.scope); }));
});
