// This script runs after the dialog markup, before the deferred atlas application.
(() => {
  const view = JSON.parse(document.getElementById('atlas-routes').textContent);
  const params = new URLSearchParams(location.search);
  let language = params.get('lang');
  if (!['zh','en'].includes(language)) {
    try { language = localStorage.getItem('biofigure-atlas-lang'); } catch {}
  }
  const chinese = language === 'zh';
  const selected = params.get('figure');
  const type = params.get('type');
  const grid = document.getElementById('grid');
  // The small route table can resolve every known card even if the richer
  // miniature index is late or unavailable. Validate the original path per row.
  const known = Object.fromEntries(view.cards.map(row => [row[0], [row[5], row[1]]]));
  window.biofigureCardPreviews = {version:1, figures:Object.assign(known,view.first)};
  const categoryGallery = document.getElementById('category-gallery');
  if (type === 'graphical-abstracts' && categoryGallery) {
    categoryGallery.hidden = false;
    categoryGallery.search = '?view=gallery&lang=' + (chinese ? 'zh' : 'en');
    categoryGallery.querySelector('[data-copy]').textContent = chinese ? '可编辑画廊' : 'Editable gallery';
  }
  const network = ['https:', 'http:'].includes(location.protocol);
  let offline;
  function readOffline() {
    if (!offline) offline = new Promise(resolve => {
      const script = document.createElement('script');
      script.src = './card-previews/offline.js';
      script.onload = () => resolve(window.biofigureOffline);
      script.onerror = () => resolve(null);
      document.head.append(script);
    });
    return offline;
  }
  function readJSON(path) {
    const controller = new AbortController();
    const timer = setTimeout(() => controller.abort(), 15000);
    return fetch(path, {signal:controller.signal}).then(response => {
      if (!response.ok) throw new Error('HTTP ' + response.status);
      return response.json();
    }).finally(() => clearTimeout(timer));
  }
  const catalogSource = document.getElementById('atlas-data').dataset.catalogSrc || './gallery.json';
  window.biofigureCatalogReady = network ? readJSON(catalogSource).catch(() => null) : Promise.resolve(null);
  window.biofigureOfflineCatalog = async () => (await readOffline())?.catalog;
  window.biofigureCardPreviewsReady = (network ? readJSON('./card-previews/index.json') : readOffline().then(data=>data?.previews))
    .then(data => { if (data?.version === 1 && data.figures) window.biofigureCardPreviews = data; })
    .catch(() => {});
  function makeImage(row, priority) {
    const image = new Image();
    image.alt = '';
    image.decoding = 'async';
    image.loading = priority ? 'eager' : 'lazy';
    if (priority) image.fetchPriority = 'high';
    const seed = view.first[row[0]];
    if (seed) {
      image.width = seed[2];
      image.height = seed[3];
      image.className = 'atlas-preview';
      image.style.backgroundImage = 'url(data:image/webp;base64,' + seed[4] + ')';
    }
    image.src = 'card-previews/' + row[1];
    return image;
  }
  const direct = selected && view.cards.find(row => row[0] === selected);
  if (direct) {
    const detail = document.getElementById('detail');
    const preview = makeImage(direct, true);
    preview.id = 'detail-initial-image';
    preview.alt = direct[chinese ? 3 : 2];
    document.getElementById('detail-title').textContent = preview.alt;
    document.getElementById('detail-figure').append(preview);
    detail.classList.add('initial-detail');
    detail.showModal();
    const close = document.getElementById('close');
    close.addEventListener('click', () => { if (detail.classList.contains('initial-detail')) detail.close(); });
    detail.addEventListener('close', () => {
      if (detail.classList.contains('initial-detail')) window.biofigureDismissedFigure = selected;
    }, {once:true});
  }
  const initial = type ? view.cards.filter(row => row[4].includes(type)) : view.cards;
  const items = initial.slice(0, 12).map((row, i) => {
    const entry = document.createElement('article');
    entry.className = 'figure-entry';
    entry.dataset.figureId = row[0];
    const link = document.createElement('a');
    link.className = 'card action';
    const target = new URL(location.href);
    target.searchParams.set('figure', row[0]);
    target.hash = '';
    link.href = target.href;
    const media = document.createElement('span');
    media.className = 'card-media';
    media.append(makeImage(row, !direct && i === 0 && location.hash === '#catalog'));
    const title = document.createElement('strong');
    title.textContent = row[chinese ? 3 : 2];
    link.append(media,title);
    entry.append(link);
    return entry;
  });
  grid.replaceChildren(...items);
})();
