/* Deixa a app abrir sem internet, com a ultima versao vista de cada pagina.
   Paginas: tenta sempre a internet primeiro (sem a memoria de 10 minutos do GitHub Pages); so se falhar usa a guardada.
   As fotos dos discos (eBay/Discogs) nao se guardam: ocupariam centenas de MB. */
const CAIXA="w45-1";
const BASE=["index.html","loja.html","procuro.html","desejos.html","app.js","app.webmanifest","icone-192.png","favicon.ico"];
self.addEventListener("install",e=>{
  // cada ficheiro por si: se um falhar, os outros ficam guardados
  e.waitUntil(caches.open(CAIXA).then(c=>Promise.allSettled(BASE.map(u=>c.add(new Request(u,{cache:"no-cache"}))))).then(()=>self.skipWaiting()));
});
self.addEventListener("activate",e=>{
  e.waitUntil(caches.keys().then(ks=>Promise.all(ks.filter(k=>k!==CAIXA).map(k=>caches.delete(k)))).then(()=>self.clients.claim()));
});
self.addEventListener("fetch",e=>{
  const r=e.request;if(r.method!=="GET")return;
  const u=new URL(r.url),meu=u.origin===location.origin;
  if(meu){
    // guarda sem o "?...": a mesma pagina so uma vez
    const chave=u.origin+(u.pathname.endsWith("/")?u.pathname+"index.html":u.pathname);
    e.respondWith((async()=>{
      const c=await caches.open(CAIXA);
      try{const n=await fetch(r.mode==="navigate"?new Request(r.url,{cache:"no-cache"}):r,r.mode==="navigate"?undefined:{cache:"no-cache"});if(n.ok)e.waitUntil(c.put(chave,n.clone()));return n}
      catch(err){const g=await c.match(chave);if(g)return g;throw err}
    })());
  }else if(/^fonts\.(googleapis|gstatic)\.com$/.test(u.hostname)){
    e.respondWith((async()=>{const c=await caches.open(CAIXA),g=await c.match(r);if(g)return g;const n=await fetch(r);if(n.ok)e.waitUntil(c.put(r,n.clone()));return n})());
  }
});
