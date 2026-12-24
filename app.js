/* App "45 Records" (site instalavel): o mesmo ficheiro para as 4 paginas.
   No telemovel (ecra ate 700px) troca os botoes do topo por um menu em baixo, junta os filtros num botao
   e poe os discos em duas colunas. Tambem regista o sw.js (abrir sem internet).
   So faz isto na app instalada: quem visita o site no browser ve-o como sempre, sem convite para instalar. */
(()=>{
addEventListener("beforeinstallprompt",e=>e.preventDefault());
if(!matchMedia("(display-mode: standalone)").matches&&!navigator.userAgent.includes("App45Records"))return;   // App45Records: a app Android (apk.yml)
const css=`
#app-nav,#app-filtros{display:none}
#app-rede{position:fixed;left:50%;transform:translateX(-50%);top:8px;z-index:40;background:#f1e49c;color:#000;font:600 12.5px/1.3 "IBM Plex Sans",system-ui,sans-serif;border-radius:999px;padding:5px 14px;white-space:nowrap}
@media (max-width:700px){
  .wrap{padding:12px 12px calc(86px + env(safe-area-inset-bottom,0px))}
  header{padding:8px 14px;border-radius:18px;gap:12px;margin-bottom:12px;flex-wrap:nowrap}
  header .logo{height:52px}
  h1{font-size:24px}
  h1 .sub{font-size:11px;margin-top:4px;line-height:1.25}
  .nav,.subnav{display:none}
  .aviso,.vend{font-size:12.5px;margin:0 0 10px}
  .resumo{margin:0 0 10px;font-size:13px}
  /* listas compridas de botoes: uma so linha que se arrasta para o lado */
  #estilos,#paises{flex-wrap:nowrap;overflow-x:auto;justify-content:flex-start;scrollbar-width:none;margin:0 -12px 10px;padding:10px 12px 4px}
  #estilos::-webkit-scrollbar,#paises::-webkit-scrollbar{display:none}
  #estilos .rotulo,#paises .rotulo{flex:none;align-self:center;margin:0 4px 0 0;font-size:15px}
  #estilos .tab,#paises .tab{flex:none}
  #tabs{gap:8px}
  #tabs .tab{font-size:15px;padding:7px 14px}
  .escolha{padding:10px 0 20px}
  .escolha .logo-grande{height:110px}
  .grid,.list.grid{grid-template-columns:repeat(2,minmax(0,1fr));gap:10px}
  .card .row,.card .row1{flex-wrap:wrap;gap:0 6px}
  /* filtros */
  #app-filtros{display:flex;justify-content:center;margin:0 0 12px}
  #app-filtros[hidden]{display:none}
  #app-filtros button{font:600 15px/1 "IBM Plex Sans",system-ui,sans-serif;color:#eef1dc;background:#000;border:2px solid #eef1dc;border-radius:999px;padding:11px 22px;min-height:44px}
  #app-filtros button.ativo{border-color:#e5743a;color:#e5743a}
  body:not(.app-filtros) .bar{display:none}
  .bar,.bar .tools{flex-direction:column;align-items:stretch;margin-left:0;width:100%;gap:10px}
  .bar select,.bar input[type=search]{width:100%;min-height:44px;font-size:16px}
  .bar .tools label{min-height:36px;font-size:15px}
  .bar .view{align-self:flex-start}
  .bar .view button{min-height:40px;padding:4px 18px}
  .bar .info,.bar .conta{margin:0;text-align:center}
  .lateral{bottom:calc(env(safe-area-inset-bottom,0px) + 76px)!important}
  /* menu em baixo */
  #app-nav{display:flex;position:fixed;left:0;right:0;bottom:0;z-index:30;background:#000;border-top:2px solid #3b3a33;padding-bottom:env(safe-area-inset-bottom,0px)}
  #app-nav a{flex:1 1 0;min-width:0;display:flex;flex-direction:column;align-items:center;gap:3px;padding:9px 2px 8px;text-decoration:none;color:#b8b39d;font:600 11.5px/1.1 "IBM Plex Sans",system-ui,sans-serif;-webkit-tap-highlight-color:transparent}
  #app-nav svg{width:24px;height:24px;fill:none;stroke:currentColor;stroke-width:2;stroke-linecap:round;stroke-linejoin:round}
  #app-nav a[aria-current="page"]{color:var(--c);box-shadow:inset 0 3px 0 var(--c)}
  #app-nav a:focus-visible{outline:3px solid #e5743a;outline-offset:-3px}
}`;
document.head.append(Object.assign(document.createElement("style"),{textContent:css}));
const $=(s,r=document)=>r.querySelector(s);
const cria=(tag,props,...f)=>{const e=Object.assign(document.createElement(tag),props);e.append(...f);return e};

/* ---- menu em baixo ---- */
const pagina=location.pathname.split("/").pop()||"index.html";
const icones={
  leiloes:'<path d="M14 4l6 6M11 7l6 6M12.5 5.5l6 6M14 10l-9 9M4 21h9"/>',
  loja:'<path d="M5 8h14l-1 12H6L5 8zM9 8a3 3 0 016 0"/>',
  buscas:'<circle cx="11" cy="11" r="6.5"/><path d="M16 16l5 5"/>',
  desejos:'<circle cx="12" cy="12" r="9"/><circle cx="12" cy="12" r="3"/><path d="M12 6a6 6 0 016 6"/>',
  cadeado:'<rect x="5" y="11" width="14" height="9" rx="2"/><path d="M8 11V8a4 4 0 018 0v3"/>'};
const nav=cria("nav",{id:"app-nav"});nav.setAttribute("aria-label","App menu");
function menu(){
  // as duas paginas privadas so aparecem em separado em quem ja abriu com a palavra-passe
  let aberto=false;try{aberto=!!(localStorage.getItem("w45:s")||sessionStorage.getItem("w45:s"))}catch{}
  const it=[["index.html","Auctions","leiloes","#1f9d98"],["loja.html","My Shop","loja","#e5743a"],
    ...(aberto?[["procuro.html","eBay Searches","buscas","#b48ce0"],["desejos.html","Discogs Wants","desejos","#b48ce0"]]:[["procuro.html","Private","cadeado","#b48ce0"]])];
  nav.innerHTML="";
  for(const [href,txt,ic,cor] of it){
    const a=cria("a",{href});a.style.setProperty("--c",cor);
    a.innerHTML='<svg viewBox="0 0 24 24" aria-hidden="true">'+icones[ic]+"</svg>";a.append(cria("span",{textContent:txt}));
    if(href===pagina||(!aberto&&href==="procuro.html"&&pagina==="desejos.html"))a.setAttribute("aria-current","page");
    nav.append(a);
  }
}
menu();document.body.append(nav);
const porta=$("#porta");if(porta)new MutationObserver(menu).observe(porta,{attributes:true,attributeFilter:["hidden"]});

/* ---- filtros num botao ---- */
const barra=$(".bar");
if(barra){
  const b=cria("button",{type:"button"}),caixa=cria("div",{id:"app-filtros"},b);barra.before(caixa);
  const ferr=$("#ferramentas");   // na pagina dos leiloes os filtros so existem depois de escolher um genero
  const estado=()=>{
    const ab=document.body.classList.contains("app-filtros");
    const n=[...barra.querySelectorAll("select")].filter(s=>s.selectedIndex>0).length+[...barra.querySelectorAll("input[type=checkbox]")].filter(c=>c.checked).length+
      [...barra.querySelectorAll("input[type=search]")].filter(c=>c.value.trim()).length;
    b.textContent=(ab?"Close filters":"Filters & sort")+(n?` (${n})`:"");b.classList.toggle("ativo",n>0);b.setAttribute("aria-expanded",ab);
    caixa.hidden=!!ferr&&ferr.hidden;
  };
  b.onclick=()=>{document.body.classList.toggle("app-filtros");estado()};
  barra.addEventListener("change",estado);barra.addEventListener("input",estado);
  if(ferr)new MutationObserver(estado).observe(ferr,{attributes:true,attributeFilter:["hidden"]});
  estado();
}
/* linhas que se arrastam: deixa o botao escolhido a vista quando a pagina as refaz */
for(const id of ["estilos","paises"]){
  const l=document.getElementById(id);if(!l)continue;
  const centra=()=>{const s=$('[aria-pressed="true"]',l);if(s&&l.scrollWidth>l.clientWidth)l.scrollLeft=s.offsetLeft-l.offsetLeft-(l.clientWidth-s.offsetWidth)/2};
  new MutationObserver(centra).observe(l,{childList:true});centra();
}

/* ---- sem internet ---- */
let rede=null;
const semRede=()=>{if(navigator.onLine){rede&&rede.remove();rede=null}else if(!rede){rede=cria("div",{id:"app-rede",textContent:"Offline: last saved version"});document.body.append(rede)}};
addEventListener("online",semRede);addEventListener("offline",semRede);semRede();

if("serviceWorker" in navigator)navigator.serviceWorker.register("sw.js").catch(()=>{});
})();
