// The catalog is the single inventory for the gallery and the editable viewer.
const siteRoot = new URL('../../', location.href);
function asset(value) {
  if (typeof value !== 'string' || !value.trim()) return null;
  let url;
  try {url = new URL(value, siteRoot);} catch {return null;}
  if (!['https:', 'http:'].includes(url.protocol) || url.username || url.password) return null;
  return url.href;
}
function localResource(value) {
  const url = asset(value);
  return url && url.startsWith(siteRoot.href) ? url : null;
}
export async function fetchRows() {
  const response = await fetch(new URL('gallery.json', siteRoot), {redirect:'error'});
  if (!response.ok) throw new Error('gallery.json · HTTP ' + response.status);
  const data = await response.json(), seen = new Set();
  return data.figures.filter(row => typeof row.editable?.svg === 'string').map(row => {
    if (!row.id || seen.has(row.id.toUpperCase())) throw new Error('Invalid or duplicate case ID');
    seen.add(row.id.toUpperCase());
    const edit = row.editable, ref = row.reference || {}, name = row.title || row.chart || {};
    return {id:row.id.toUpperCase(), key:row.id, title:name.zh || name.en || row.id,
      title_en:name.en || name.zh || row.id, original:asset(edit.original) || asset(row.image) || asset(row.thumbnail),
      thumbnail:asset(row.thumbnail) || asset(row.image) || asset(edit.original),
      file:localResource(edit.svg), native:localResource(edit.pptx), version:ref.version || (ref.paper || ref.doi ? 'published' : 'unspecified'),
      paper:asset(ref.paper) || (ref.doi ? asset('https://doi.org/'+ref.doi) : null),
      attribution:asset(edit.attribution) || asset(ref.license), raster:edit.raster_fields};
  });
}

const svgNS = 'http://www.w3.org/2000/svg';
const xlink = 'http://www.w3.org/1999/xlink';
const elements = new Set('svg g defs filter metadata title desc path rect line polyline polygon circle ellipse text tspan image linearGradient radialGradient stop clipPath marker mask pattern symbol use'.split(' '));
const attributes = new Set(('id filter d x y z x1 x2 y1 y2 cx cy r rx ry fx fy width height points pathLength viewBox preserveAspectRatio '+
  'color fill fill-opacity fill-rule stroke stroke-width stroke-opacity stroke-dasharray stroke-dashoffset stroke-linecap stroke-linejoin stroke-miterlimit '+
  'opacity transform gradientTransform gradientUnits spreadMethod offset stop-color stop-opacity font-family font-size font-style font-weight text-anchor '+
  'dominant-baseline alignment-baseline baseline-shift dx dy rotate textLength lengthAdjust version role aria-label aria-labelledby aria-describedby '+
  'clip-path clip-rule clipPathUnits mask maskUnits maskContentUnits marker-start marker-mid marker-end markerWidth markerHeight markerUnits refX refY orient '+
  'patternUnits patternContentUnits patternTransform display visibility vector-effect').split(' '));
const paint = new Set(['fill', 'stroke','color','stop-color']);
const links = new Set(['filter','clip-path','mask','marker-start','marker-mid','marker-end']);
const utfID = /^[\p{L}\p{N}_:.-]+$/u;

function inspect(root, host) {
  const ids = new Set(), refs = [], collisions = new Map();
  const nodes = [root,...root.querySelectorAll('*')];
  function reject(reason){throw new Error('Unsupported SVG / SVG 含未支持的内容：' + reason);}
  function internal(value) {
    const id = value.slice(1);
    if (value[0] !== '#' || !utfID.test(id)) reject('external reference');
    refs.push(id);
  }
  for (const node of nodes) {
    const tag=node.localName;
    // Permit only the fixed, local soft shadow used in the editable brain diagram.
    // No other filter primitives, attributes, children or external targets are allowed.
    if (tag==='filter') {
      const shadow=node.firstElementChild;
      const exact=(el,spec)=>el?.namespaceURI===svgNS &&
        el.attributes.length===Object.keys(spec).length &&
        Object.entries(spec).every(([k,v])=>el.getAttribute(k)===v);
      if(node.parentElement?.localName!=='defs' || node.children.length!==1 ||
          !exact(node,{id:'soft-shadow',x:'-45%',y:'-55%',width:'190%',height:'225%'}) ||
          shadow.localName!=='feDropShadow' || shadow.children.length ||
          !exact(shadow,{dx:'-4',dy:'5',stdDeviation:'5.1','flood-color':'#121619','flood-opacity':'.48'})) reject(tag);
    }
    if(tag==='feDropShadow' && node.parentElement?.localName==='filter') continue;
    if (node.namespaceURI!==svgNS || !elements.has(tag)) reject(tag);
    if(node.hasAttribute('style')){
      const allowed = new Set(['fill','fill-opacity','fill-rule','stroke','stroke-width','stroke-opacity','stroke-linecap','stroke-linejoin','stroke-dasharray','opacity','clip-path','mask','color','stop-color','stop-opacity','font-size','font-family','font-style','font-weight','text-anchor','dominant-baseline','display','visibility']);
      const css=node.getAttribute('style');node.removeAttribute('style');
      for(const entry of css.split(';').map(part=>part.trim()).filter(Boolean)){
        const colon=entry.indexOf(':'), prop=entry.slice(0,colon).trim(), value=entry.slice(colon+1).trim();
        if(colon<1||!allowed.has(prop)||!value||/[!{}]/.test(value))reject('unsupported inline style');
        node.setAttribute(prop,value);
      }
    }
    for (const attr of node.attributes) {
      const key=attr.localName, v=attr.value.trim();
      if (attr.namespaceURI === 'http://www.w3.org/2000/xmlns/') continue;
      if (attr.namespaceURI === 'http://www.inkscape.org/namespaces/inkscape' && key==='label') continue;
      if (attr.namespaceURI === 'http://www.w3.org/XML/1998/namespace' && ['space','lang'].includes(key)) continue;
      if (attr.namespaceURI && !(key==='href' && attr.namespaceURI===xlink)) reject(attr.name);
      if (key==='href') {
        if (tag==='image' && /^data:image\/png;base64,iVBORw0KGgo[A-Za-z\d+/=\s]*$/i.test(v)) continue;
        if (tag==='image' && /^data:image\/jpeg;base64,\/9j\/[A-Za-z\d+/=\s]*$/i.test(v)) continue;
        if (['linearGradient','radialGradient','pattern','use'].includes(tag)) {internal(v); continue;}
        reject('external or unsupported image/link');
      }
      if (key==='filter' && (tag!=='path' || v!=='url(#soft-shadow)' ||
          root.querySelector('filter[id="soft-shadow"]')===null)) reject(key);
      if (!attributes.has(key)) reject(attr.name);
      if (key==='id') {
        const other=document.getElementById(v);
        if (!utfID.test(v) || ids.has(v)) reject('duplicate or invalid ID');
        if (other && (other===host || !host.contains(other))) collisions.set(v,'');
        ids.add(v);
      }
      if (paint.has(key) || links.has(key)) {
        const local = /^url\((#[^()\s]+)\)$/.exec(v);
        if (local) {internal(local[1]);continue;}
        if (links.has(key) ? v!=='none' : !/^(?:[a-z]+|#[\da-f]{3,8}|(?:rgb|hsl)a?\([\d.,% +\-/]+\))$/i.test(v)) reject(key);
      } else if (key!=='aria-label' && (/[\\;{}]/.test(v) || /url\s*\(|var\s*\(|\/\*/i.test(v))) reject(key);
    }
  }
  if(refs.some(ref=>!ids.has(ref))) reject('missing internal target');
  // Some figures name the paper background “paper”, which is also a toolbar ID.
  for(const old of collisions.keys()) {
    let name='art-'+old;
    while(ids.has(name)||document.getElementById(name)) name='art-'+name;
    collisions.set(old,name);ids.add(name);
  }
  if(collisions.size) rewriteIds(root,collisions);
  return collisions;
}


function rewriteIds(root, replacements) {
  for(const node of [root,...root.querySelectorAll('*')]) {
    if(replacements.has(node.id)) node.id=replacements.get(node.id);
    for(const attr of node.attributes) {
      const key=attr.localName,v=attr.value;
      if(key==='href'&&v[0]==='#'&&replacements.has(v.slice(1))) attr.value='#'+replacements.get(v.slice(1));
      else if(paint.has(key)||links.has(key)) attr.value=v.replace(/^url\(#([^()]+)\)$/, (all,id)=>replacements.has(id)?'url(#'+replacements.get(id)+')':all);
      else if(key==='aria-labelledby'||key==='aria-describedby') attr.value=v.split(/\s+/).map(id=>replacements.get(id)||id).join(' ');
    }
  }
}
const originals=new WeakMap();
export function exportSvg(svg) {
  const clone=svg.cloneNode(true), map=originals.get(svg);
  if(map?.size)rewriteIds(clone,new Map([...map].map(([a,b])=>[b,a])));
  return new XMLSerializer().serializeToString(clone);
}
function makeInteractive(svg) {
  const contentGroup=g=>!g.closest('defs,marker,pattern,symbol,mask,clipPath');
  if([...svg.querySelectorAll('g[id]')].some(contentGroup)) return;
  let n=0;
  for(const child of [...svg.children]) {
    if(!['g','path','rect','circle','ellipse','line','polygon','polyline','text','image','use','svg'].includes(child.localName))continue;
    let group=child;
    if(child.localName!=='g'){
      group=document.createElementNS(svgNS,'g');child.replaceWith(group);group.append(child);
    }
    let id;
    do {id='layer-'+(++n);} while(svg.querySelector('[id="'+id+'"]')||document.getElementById(id));
    group.id=id;
  }
  if (![...svg.querySelectorAll('g[id]')].some(contentGroup)) throw new Error('No movable artwork / 未找到可移动图层');
}

export async function loadSvg(row,host,signal) {
  if (!row.file) throw new Error('SVG must be hosted in this gallery / SVG 需存放在本站图库内');
  const response=await fetch(row.file,{signal,redirect:'error',credentials:'same-origin'});
  if(!response.ok)throw new Error('SVG · HTTP '+response.status);
  const xml=await response.text();
  if (/<!DOCTYPE|<!ENTITY|<\?(?!xml(?:\s|\?>))/i.test(xml)) throw new Error('Unsupported SVG declaration / SVG 声明不受支持');
  const doc=new DOMParser().parseFromString(xml,'image/svg+xml'), root=doc.documentElement;
  if (root.localName!=='svg' || doc.querySelector('parsererror')) throw new Error('Invalid SVG / SVG 文件无效');
  const map=inspect(root,host);
  const svg=document.importNode(root,true);
  makeInteractive(svg);
  originals.set(svg,map);
  return svg;
}
