// Service worker tối giản cho Web PWA Ngọc Thanh.
// Chỉ lưu trang báo mất mạng; không cache ứng dụng, dữ liệu hay API,
// nên bản mới luôn được tải từ máy chủ và không có dữ liệu cũ.
const PREFIX = 'ngoc-thanh-offline-';
const CACHE = PREFIX + 'v2';
const OFFLINE_URL = 'offline.html';

self.addEventListener('install', (event) => {
  event.waitUntil(
    caches.open(CACHE)
      .then((cache) => cache.add(new Request(OFFLINE_URL, { cache: 'reload' })))
      .then(() => self.skipWaiting()),
  );
});

self.addEventListener('activate', (event) => {
  event.waitUntil(
    caches.keys()
      .then((keys) => Promise.all(keys.filter((k) => k.startsWith(PREFIX) && k !== CACHE).map((k) => caches.delete(k))))
      .then(() => self.clients.claim()),
  );
});

self.addEventListener('fetch', (event) => {
  if (event.request.mode !== 'navigate') return;
  event.respondWith(
    fetch(event.request).catch(() =>
      caches.match(OFFLINE_URL, { cacheName: CACHE }).then((r) => r || Response.error()),
    ),
  );
});
