import {fetchRows, loadSvg, exportSvg} from './catalog.js?v=8b5e66e3a79e';
(() => {
  'use strict';
  const byId = id => document.getElementById(id);
  let rows = [], inflight;
  const message = byId('viewer-status');
  const menu = byId('case'), layers = byId('layers'), host = byId('right');
  const collection = document.documentElement.classList.contains('collection-view');
  const initialCards = new Map([...byId('collection-seed').content.children].map(card=>[card.dataset.key,card]));
  function previewSource(row, board=false) {
    const card = initialCards.get(row.id), source = card?.dataset.source;
    if (source && new URL(source, new URL('../../',location.href)).href === row.thumbnail) {
      const original = card.dataset.original;
      if (board && original && new URL(original,new URL('../../',location.href)).href === row.original && card.dataset.display) {
        return new URL(card.dataset.display, location.href).href;
      }
      const preview = card.querySelector('img')?.getAttribute('src');
      if (preview) return new URL(preview,location.href).href;
    }
    return row.thumbnail;
  }
  const single = document.documentElement.classList.contains('single-figure');
  const pair = document.querySelector('.pair'), rail = single ? null : byId('rail'), download = byId('download');
  const states = new Map(), thumbs = [];
  const reduced = matchMedia('(prefers-reduced-motion: reduce)');
  let shown = -1, requested = -1, sequence = 0, state, drag, selected, exportUrl;
  let locale = readLocale();
  const word = (en, zh) => locale === 'en' ? en : zh;
  const title = row => word(row.title_en, row.title);
  const option = (value, text) => new Option(text, value);

  function readLocale() {
    const query = new URL(location.href).searchParams.get('lang');
    if (query === 'zh' || query === 'en') return query;
    try {
      const saved = localStorage.getItem('biofigure-atlas-lang') || localStorage.getItem('biofigure-review-lang');
      if (saved === 'zh' || saved === 'en') return saved;
    } catch {}
    return 'en';
  }

  function currentCase() {
    const hash = location.hash.slice(1).toUpperCase();
    return hash ? rows.findIndex(row => row.id === hash) : 0;
  }

  function setLocation(index, push) {
    const url = new URL(location.href);
    url.hash = rows[index].id;
    url.searchParams.set('lang', locale);
    if (url.href !== location.href) {
      try { history[push ? 'pushState' : 'replaceState'](null, '', url); } catch {}
    }
  }

  function setLocaleLinks() {
    for (const id of ['back-gallery', 'to-about']) {
      const link = byId(id);
      if (!link) continue;
      const url = new URL(link.getAttribute('href'), location.href);
      url.searchParams.set('lang', locale);
      link.href = url.href;
    }
  }

  function galleryURL() {
    const url=new URL('./',location.href);
    url.searchParams.set('view','gallery');
    const page=galleryPages.pageForIndex(requested);
    if(page>1)url.searchParams.set('page',page);
    url.searchParams.set('lang',locale);
    return url.href;
  }

  let collectionReady=false;
  function renderCollection() {
    const grid=byId('collection-grid');
    const existing=new Map([...grid.children].map(card=>[card.dataset.key,card]));
    const active=grid.contains(document.activeElement) ? document.activeElement.dataset.key : null;
    const {start,end}=galleryPages.range(rows.length);
    const nodes=rows.slice(start,end).map((row,i)=>{
      let card=existing.get(row.id);
      if(!card){
        card=document.createElement('a');
        card.className='collection-card';
        card.dataset.key=row.id;
        card.innerHTML='<span class="collection-image"></span><span class="collection-caption"><span class="collection-title"></span><span class="collection-open" aria-hidden="true">↗</span></span>';
      }
      const titleNode=card.querySelector('.collection-title');
      titleNode.dataset.en=row.title_en;
      titleNode.dataset.zh=row.title;
      const frame=card.querySelector('.collection-image'), src=previewSource(row);
      let img=frame.querySelector('img');
      if(src){
        if(!img){img=new Image();img.alt='';img.loading=i<4?'eager':'lazy';img.decoding='async';frame.append(img);}
        setEditableArtwork(img, src);
      }else{frame.replaceChildren();}
      return card;
    });
    if(nodes.length!==grid.childElementCount || nodes.some((n,i)=>n!==grid.children[i])){
      grid.replaceChildren(...nodes);
      if(active)nodes.find(node=>node.dataset.key===active)?.focus({preventScroll:true});
    }
    byId('collection-count').textContent=String(rows.length);
  }

  function createState(svg) {
    const groups = [...svg.querySelectorAll('g[id]')];
    return {svg, groups, textCount: svg.querySelectorAll('text').length, undo: []};
  }

  // Draw the selection around the SVG, so the downloaded artwork stays clean.
  const outline = document.createElement('span');
  outline.setAttribute('aria-hidden', 'true');
  outline.style.cssText = 'position:absolute;pointer-events:none;outline:1.5px dashed #3777c5;outline-offset:2px;border-radius:2px;z-index:1';
  host.style.position = 'relative';
  host.tabIndex = 0;
  host.setAttribute('aria-keyshortcuts', 'ArrowUp ArrowDown ArrowLeft ArrowRight');
  function paintSelection() {
    outline.hidden = !selected;
    if (!selected) return;
    const box = selected.getBoundingClientRect(), frame = host.getBoundingClientRect();
    outline.style.left = (box.left - frame.left - host.clientLeft) + 'px';
    outline.style.top = (box.top - frame.top - host.clientTop) + 'px';
    outline.style.width = box.width + 'px';
    outline.style.height = box.height + 'px';
  }

  function choose(group) {
    selected = group;
    layers.value = group?.id || '';
    paintSelection();
  }
  new ResizeObserver(paintSelection).observe(host);

  function revokeExport() {
    if (exportUrl) URL.revokeObjectURL(exportUrl);
    exportUrl = null;
  }
  function syncEditButtons() {
    byId('undo').disabled = !state.undo.length;
    byId('reset').disabled = !state.undo.length;
    revokeExport();
    download.href = rows[shown].file;
  }

  function localize() {
    document.documentElement.lang = locale === 'en' ? 'en' : 'zh-CN';
    for (const element of document.querySelectorAll('[data-en][data-zh]')) {
      element.textContent = element.dataset[locale === 'en' ? 'en' : 'zh'];
    }
    setLocaleLinks();
    const toggle = byId('toggle-language');
    toggle.textContent = word('中文', 'EN');
    toggle.lang = word('zh-CN', 'en');
    toggle.setAttribute('aria-label', word('切换到中文', 'Switch to English'));
    if(collection){
      galleryPages.draw(byId('gallery-pages'),collectionReady?rows.length:initialCards.size,locale,galleryPages.pageURL);
      for(const card of byId('collection-grid').children){
        const url=new URL('./',location.href);
        url.searchParams.set('view','figure');url.searchParams.set('lang',locale);
        url.hash=card.dataset.key;card.href=url.href;
      }
      document.title=word('Editable gallery · BioFigure','可编辑画廊 · BioFigure');
      return;
    }
    byId('browse-figures').href=galleryURL();
    byId('prev').setAttribute('aria-label', word('Previous case', '上一案例'));
    byId('next').setAttribute('aria-label', word('Next case', '下一案例'));
    layers.setAttribute('aria-label', word('Select an object group', '选择对象组'));
    host.setAttribute('aria-label', word('Editable figure. Use arrow keys to move a selected group.', '可编辑图。可用方向键移动已选对象组。'));
    rows.forEach((row, i) => {
      menu.options[i].textContent = row.id + ' · ' + title(row);
      if (thumbs[i]) {
        thumbs[i].setAttribute('aria-label', row.id + ' · ' + title(row));
        thumbs[i].title = title(row);
      }
    });
    const row = rows[requested];
    if (!row) return;
    const manuscript = row.version === 'author-manuscript';
    const original = manuscript ? word('Author manuscript original', '作者稿原图') : row.version === 'published' ? word('Published original', '出版原图') : word('Original figure', '原图');
    document.querySelector('.pair section:first-child h2').textContent = original;
    byId('src').alt = original + ' · ' + title(row);
    if (single) {
      byId('figure-name').textContent = title(row);
      const card = new URL('../../',location.href);
      card.searchParams.set('figure',row.key);
      card.searchParams.set('lang',locale);
      byId('return-card').href = card.href;
    }
    if (byId('case-title')) byId('case-title').textContent = title(row);
    if (byId('case-id')) byId('case-id').textContent = row.id;
    document.title = row.id + ' · ' + title(row) + ' · BioFigure';
    if (!state) return;
    const raster = row.raster ?? state.svg.querySelectorAll('image').length;
    layers.options[0].textContent = word('Choose an object group', '选择对象组');
    byId('facts').textContent = word(
      state.groups.length + ' named groups · ' + state.textCount + ' text objects · ' + raster + ' image objects',
      state.groups.length + ' 个具名组 · ' + state.textCount + ' 个文本对象 · ' + raster + ' 个图像对象'
    ) + (raster ? word('. Original image fields remain individually movable.', row.note ? '。' + row.note : '。图像对象可独立移动。') : '');
  }

  function revealThumb(i) {
    if (!rail) return;
    thumbs.forEach((button, index) => button.setAttribute('aria-pressed', String(i === index)));
    const node = thumbs[i], box = node.getBoundingClientRect(), outer = rail.getBoundingClientRect();
    const delta = box.left < outer.left ? box.left - outer.left : Math.max(0, box.right - outer.right);
    if (delta) rail.scrollBy({left: delta, behavior: reduced.matches ? 'instant' : 'smooth'});
  }

  function mount(i) {
    const row = rows[i];
    shown = i;
    state = states.get(i);
    message.textContent = '';
    byId('retry-load').hidden = true;
    host.hidden = false;
    layers.disabled = false;
    drag = null;
    host.replaceChildren(state.svg, outline);
    layers.replaceChildren(option('', ''), ...state.groups.map(group => option(group.id, group.id)));
    choose(null);
    download.hidden = false;
    download.download = row.id + '.svg';
    const native = byId('native');
    native.hidden = !row.native;
    if (row.native) { native.href = row.native; native.download = row.id + '.pptx'; }
    else native.removeAttribute('href');
    syncEditButtons();
    byId('count').textContent = (i + 1) + ' / ' + rows.length;
    localize();
    revealThumb(i);
    pair.removeAttribute('aria-busy');

  }

  async function show(i, push = false) {
    if (!rows.length) return;
    i = (i + rows.length) % rows.length;
    if (push) setLocation(i, true);
    menu.value = String(i);
    const ticket = ++sequence;
    requested = i;
    inflight?.abort();
    if (i === shown && state) {pair.removeAttribute('aria-busy'); message.textContent='';return;}
    const row=rows[i];
    shown=-1; state=null; drag=null; selected=null;
    host.replaceChildren();
    host.hidden=false;
    revokeExport();
    download.hidden=true; download.removeAttribute('href');
    byId('native').hidden=true; byId('native').removeAttribute('href');
    for(const id of ['undo','reset','layers']) byId(id).disabled=true;
    layers.replaceChildren();byId('facts').textContent='';
    pair.setAttribute('aria-busy','true');
    byId('retry-load').hidden=true;
    message.textContent=word('Loading figure…','正在加载图形…');
    byId('count').textContent=(i+1)+' / '+rows.length;
    setEditableArtwork(byId('src'), previewSource(row,true));
    for (const [id, url] of [['paper',row.paper],['credits',row.attribution],['full-original',row.original]]) {
      const a=byId(id); a.hidden=!url;
      if(url) a.href=url; else a.removeAttribute('href');
    }
    localize(); revealThumb(i);
    const controller=inflight=new AbortController();
    try {
      const incoming = states.get(i) || createState(await loadSvg(rows[i],host,controller.signal));
      if (ticket!==sequence) return;
      states.set(i,incoming);
      mount(i);
    } catch(error) {
      if (ticket!==sequence) return;
      failure(error,rows[i]);
    }
  }

  function createMenu() {
  rows.forEach((row, i) => {
    menu.add(option(String(i), row.id));
    if (!rail) return;
    const button = document.createElement('button'), img = new Image(), label = document.createElement('span');
    button.type = 'button';
    button.className = 'case-thumb';
    img.loading = 'lazy'; img.decoding = 'async'; img.alt = ''; if (row.thumbnail) setEditableArtwork(img,previewSource(row));
    label.textContent = row.id;
    button.append(img, label);
    button.addEventListener('click', () => show(i, true));
    rail.append(button);
    thumbs.push(button);
  });
  }
  byId('prev').onclick = () => show(requested - 1, true);
  byId('next').onclick = () => show(requested + 1, true);
  menu.onchange = () => show(Number(menu.value), true);
  byId('toggle-language').onclick = () => {
    locale = locale === 'en' ? 'zh' : 'en';
    try {
      localStorage.setItem('biofigure-review-lang', locale);
      localStorage.setItem('biofigure-atlas-lang', locale);
    } catch {}
    if (collection){
      const url=new URL(location.href);
      url.searchParams.set('lang',locale);
      history.replaceState(null,'',url);
    }else if (requested>=0) setLocation(requested, false);
    localize();
  };
  function restoreLocation() {
    locale = readLocale();
    localize();
    if(collection){refreshCollectionPage();return;}
    const next=currentCase();
    if(next<0){++sequence;inflight?.abort();requested=-1;failure(new Error('Unknown case / 未找到该案例：'+location.hash.slice(1)));return;}
    if (requested !== next) show(next);
  }
  function refreshCollectionPage(){
    if(collectionReady)renderCollection();else renderSeedPage(locale);
    localize();
  }
  if(collection)galleryPages.navigate(byId('gallery-pages'),byId('collection-heading'),refreshCollectionPage);
  window.addEventListener('popstate', restoreLocation);
  window.addEventListener('hashchange', restoreLocation);

  function remember(group) { state.undo.push([group, group.getAttribute('transform')]); }
  function shift(group, previous, x, y) {
    group.setAttribute('transform', 'translate(' + x + ' ' + y + ')' + (previous ? ' ' + previous : ''));
    paintSelection();
  }
  function point(group, e) {
    return new DOMPoint(e.clientX, e.clientY).matrixTransform(group.parentElement.getScreenCTM().inverse());
  }

  host.addEventListener('pointerdown', e => {
    if (!state || !e.isPrimary || e.button !== 0 || shown !== requested) return;
    const group = selected?.contains(e.target) ? selected : e.target.closest('g[id]');
    if (!group || !state.svg.contains(group)) {choose(null); return;}
    choose(group);
    host.focus({preventScroll: true});
    drag = {id:e.pointerId, group, start:point(group,e), before:group.getAttribute('transform'), changed:false};
    host.setPointerCapture(e.pointerId);
    e.preventDefault();
  });
  host.addEventListener('pointermove', e => {
    if (!drag || drag.id !== e.pointerId) return;
    const p = point(drag.group, e), x = p.x - drag.start.x, y = p.y - drag.start.y;
    if (!drag.changed) {
      if (Math.abs(x) + Math.abs(y) < .4) return;
      remember(drag.group); drag.changed = true; syncEditButtons();
    }
    shift(drag.group, drag.before, x, y);
  });
  for (const type of ['pointerup', 'pointercancel', 'lostpointercapture']) {
    host.addEventListener(type, e => {if (drag?.id === e.pointerId) drag = null;});
  }
  layers.onchange = () => {
    choose(state.groups.find(group => group.id === layers.value) || null);
    if (selected) host.focus({preventScroll:true});
  };
  host.addEventListener('keydown', e => {
    if (!selected || shown !== requested || e.altKey || e.ctrlKey || e.metaKey) return;
    const axes = {ArrowLeft:[-1,0], ArrowRight:[1,0], ArrowUp:[0,-1], ArrowDown:[0,1]};
    if (!Object.hasOwn(axes,e.key)) return;
    e.preventDefault();
    const [x,y] = axes[e.key], step = e.shiftKey ? 10 : 1;
    remember(selected);
    shift(selected,selected.getAttribute('transform'),x*step,y*step);
    syncEditButtons();
  });
  byId('undo').onclick = () => {
    const change = state.undo.pop();
    if (!change) return;
    const [group, transform] = change;
    if (transform === null) group.removeAttribute('transform');
    else group.setAttribute('transform', transform);
    choose(group);
    syncEditButtons();
  };
  byId('reset').onclick = () => {
    while (state.undo.length) {
      const [group, previous] = state.undo.pop();
      if (previous===null) group.removeAttribute('transform');
      else group.setAttribute('transform',previous);
    }
    mount(shown);
  };
  download.addEventListener('click', () => {
    if (!state) return;
    revokeExport();
    const file = new Blob([exportSvg(state.svg)], {type:'image/svg+xml;charset=utf-8'});
    exportUrl = URL.createObjectURL(file);
    download.href = exportUrl;
  });
  function failure(error,row) {
    state=null;shown=-1;selected=null;drag=null;
    pair.removeAttribute('aria-busy');
    host.replaceChildren();host.hidden=false;
    if (!row) setEditableArtwork(byId('src'), null);
    const links=row?['download','native']:['download','native','paper','credits','full-original'];
    for(const id of links) {byId(id).removeAttribute('href');byId(id).hidden=true;}
    for(const id of ['undo','reset','layers']) byId(id).disabled=true;
    layers.replaceChildren();byId('facts').textContent='';
    for(const id of ['figure-name','case-title']) byId(id).textContent=row?title(row):'';
    const back=byId('return-card'),browse=byId('browse-figures');
    if(row){
      const card=new URL('../../',location.href);card.searchParams.set('figure',row.key);card.searchParams.set('lang',locale);back.href=card.href;
      browse.href=galleryURL();
    }else{
      back.href=byId('back-gallery').href;browse.href=galleryURL();
      byId('count').textContent='';menu.selectedIndex=-1;thumbs.forEach(t=>t.setAttribute('aria-pressed','false'));
    }
    byId('case-id').textContent=row?.id||'';
    if(row){byId('count').textContent=(requested+1)+' / '+rows.length;revealThumb(requested);}
    message.textContent=word('Unable to open ','无法打开 ')+(row?.id||'gallery.json')+' · '+error.message;
    byId('retry-load').hidden=false;
  }
  async function start() {
    localize();
    try {
      rows=await fetchRows();
      if(collection){
        collectionReady=true;renderCollection();localize();
        byId('collection-status').textContent=rows.length?'':word('No editable figures yet.','暂时没有可编辑图。');
        byId('collection-retry').hidden=true;
        return;
      }
      if(!rows.length) throw new Error('No editable figures / 图库中尚无可编辑图');
      createMenu();localize();
      const id=location.hash.slice(1);
      if(id&&!rows.some(r=>r.id===id.toUpperCase())) {
        failure(new Error('Unknown case / 未找到该案例：'+id));
        return;
      }
      await show(currentCase());
    } catch(error){
      if(collection){
        byId('collection-status').textContent=word('The latest collection could not be loaded.','未能加载最新图廊。');
        byId('collection-retry').hidden=false;
      }else failure(error);
    }
  }
  byId('collection-retry').onclick=start;
  byId('retry-load').onclick=()=>{
    if(!rows.length){start();return;}
    const index=currentCase();
    if(index>=0)show(index);
    else failure(new Error('Unknown case / 未找到该案例：'+location.hash.slice(1)));
  };
  start();
})();
