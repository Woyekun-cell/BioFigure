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
  // The early route and the hydrated viewer use the same image URL and image node.
  const known = Object.fromEntries(view.cards.map(row => [
    row[0], [row[5], row[1], row[7], row[8], row[6], row[9], row[10]]
  ]));
  window.biofigureCardPreviews = {version:2, figures:known};
  const categoryGallery = document.getElementById('category-gallery');
  if (type === 'graphical-abstracts' && categoryGallery) {
    categoryGallery.hidden = false;
    categoryGallery.search = '?view=gallery&lang=' + (chinese ? 'zh' : 'en');
    categoryGallery.querySelector('[data-copy]').textContent = chinese ? '可编辑画廊' : 'Editable gallery';
  }
  const version = document.getElementById('atlas-data').dataset.version;
  const asset = path => version ? path+'?v='+encodeURIComponent(version) : path;
  const network = ['https:', 'http:'].includes(location.protocol);
  let offline;
  function readOffline() {
    if (!offline) offline = new Promise(resolve => {
      const script = document.createElement('script');
      script.src = asset('./card-previews/offline.js');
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
  window.biofigureCatalogReady = network ? readJSON(asset(catalogSource)).catch(() => null) : Promise.resolve(null);
  window.biofigureOfflineCatalog = async () => (await readOffline())?.catalog;
  window.biofigureCardPreviewsReady = (network ? readJSON(asset('./card-previews/index.json')) : readOffline().then(data=>data?.previews))
    .then(data => { if (data?.version === 2 && data.figures) window.biofigureCardPreviews = data; })
    .catch(() => {});
  function paintImage(image, url, backup, width, height) {
    if (!url || image.dataset.previewUrl === url) return;
    image.dataset.previewUrl = url;
    image.dataset.previewState = 'loading';
    image.decoding = 'async';
    if (width && height) { image.width = width; image.height = height; }
    const current = () => image.dataset.previewUrl === url;
    image.onload = async () => {
      const src = image.currentSrc;
      try {
        await image.decode();
        if (current() && src === image.currentSrc) image.dataset.previewState = 'ready';
      } catch {
        if (current() && src === image.currentSrc) failed();
      }
    };
    function failed() {
      if (!current()) return;
      if (backup && image.getAttribute('src') === url && backup !== url) {
        image.src = backup;
        return;
      }
      image.dataset.previewState = 'error';
      const frame = image.parentElement;
      if (frame?.id !== 'detail-figure' || frame.querySelector('.retry-preview')) return;
      const retry = document.createElement('button');
      retry.className = 'zoom retry-preview';
      retry.type = 'button';
      retry.textContent = document.documentElement.lang.startsWith('zh') ? '重新加载预览' : 'Retry preview';
      retry.onclick = () => {
        retry.remove();
        delete image.dataset.previewUrl;
        paintImage(image, url, backup, width, height);
      };
      frame.append(retry);
    }
    image.onerror = failed;
    image.src = url;
  }
  window.biofigurePaintPreview = paintImage;
  function makeImage(row, priority, large = false) {
    const image = new Image();
    image.alt = '';
    image.loading = priority ? 'eager' : 'lazy';
    if (priority) image.fetchPriority = 'high';
    const file = large && row[6] || row[1];
    const width = large && row[9] || row[7];
    const height = large && row[10] || row[8];
    image.dataset.figure = row[0];
    image.dataset.thumbnail = row[5];
    paintImage(image, 'card-previews/' + file, null, width, height);
    return image;
  }
  const direct = selected && view.cards.find(row => row[0] === selected);
  if (direct) {
    const detail = document.getElementById('detail');
    const preview = makeImage(direct, true, true);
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
  const {start,end} = galleryPages.range(initial.length);
  const seeded = params.get('q') || params.get('files') ? [] : initial.slice(start,end);
  const items = seeded.map((row, i) => {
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
