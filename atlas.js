"use strict";
const copy = {
  en:{
    editableAbstracts:"Editable gallery",
    title:"Figure Atlas", skip:"Skip to figures", catalog:"Gallery", allFiles:"Any files", withCode:"With plotting code", withData:"With plot data",
    withBoth:"With code and data", galleryLayout:"Gallery layout", fileFilter:"Filter by available files", gridMode:"Grid", largeMode:"Large",
    skyIntro:"A figure atlas for genomics and multi-omics.",
    skyDescription:"Open a figure for available code and data.",
    skyExplore:"Explore the atlas",
    skyPulse:"Pulse", skyScroll:"Scroll to the figures", skyPause:"Pause motion", skyResume:"Resume motion",
    skyFigures:"Figures in the constellation", editorialNav:"Collections", guideNav:"Workflow",
    heroFirst:"Selected figures", heroSecond:"from the atlas.",
    intro:"Explore figures for genomics and multi-omics. Open any example to see available plotting code and data.",
    catalogHeading:"Explore the atlas", catalogIntro:"Find a chart type, figure name, or plotting package.", inspect:"Inspect figure", reviewFiles:"View code and data",
    guideTitle:"From an example to your own figure.",
    guideIntro:"BioFigure is an open-source skill for designing, drawing and reviewing figures in biological research.",
    installOrUpdate:"Local edition", readDocs:"Read the documentation", footerLine:"An open atlas for biological research figures.",
    guideSteps:[
      ["Find a reference","Start with your data","Choose a chart by the relationship you need to show. Start with matrices, genomic tracks, or groups of samples."],
      ["Inspect the figure","Read the figure at full size","Check the labels, scales, and panel alignment. Open a published example and switch to its original dimensions."],
      ["Reuse the materials","Work from the available files","Open the plotting script and input tables where provided. Check whether the example uses simulated data before adapting it."]
    ],
    browse:"Explore the atlas", categories:"Chart types", all:"All figures", more:"Show more", download:"Download figure", close:"Close figure",
    search:"Search figures or packages", empty:"No matching figures.", error:"The atlas could not load. Refresh to try again.",
    editorial:"Multi-panel figures", editorialIntro:"See how aligned tracks, annotations, and panels work together.",
    showcase:"Featured figures", prev:"Previous figure", next:"Next figure", pause:"Pause slideshow", play:"Play slideshow",
    code:"Plotting code", data:"Plot data", noCode:"No verified public plotting script for this figure.",
    noData:"No verified public plot table for this figure.", inlineData:"The plotting script generates the simulated inputs.", sim:"Simulated data", open:"Open figure",
    publisherImage:"View publisher image", viewPaper:"View paper", source:"Source",
    count:n=>n===1?"1 figure":n+" figures", types:n=>n+" chart types", zoom:"Original size"
  },
  zh:{
    editableAbstracts:"可编辑画廊",
    title:"科研图谱", skip:"跳到图库", catalog:"图库", allFiles:"不限文件", withCode:"有绘图代码", withData:"有绘图数据",
    withBoth:"有代码和数据", galleryLayout:"图库布局", fileFilter:"按可用文件筛选", gridMode:"网格", largeMode:"大图",
    skyIntro:"基因组与多组学图谱。",
    skyDescription:"点开图例，查看可用的代码和数据。",
    skyExplore:"浏览图谱",
    skyPulse:"触发脉冲", skyScroll:"向下浏览图谱", skyPause:"暂停动效", skyResume:"继续动效",
    skyFigures:"星空中的图例", editorialNav:"精选组图", guideNav:"使用流程",
    heroFirst:"科研图谱", heroSecond:"精选图例",
    intro:"浏览基因组与多组学图例，打开成图查看可用的代码和数据。",
    catalogHeading:"探索图库", catalogIntro:"按图型、图名或绘图包检索。", inspect:"查看大图", reviewFiles:"查看代码和数据",
    guideTitle:"从图例到自己的科研图。",
    guideIntro:"BioFigure 是用于生物科研图设计、绘制和审查的开源技能。",
    installOrUpdate:"本机版", readDocs:"阅读文档", footerLine:"开放的生物科研图谱。",
    guideSteps:[
      ["找图例","从数据关系出发","按需要表达的关系选图。可以先看矩阵、基因组轨道或样本分组。"],
      ["看细节","用原始尺寸查看","核对标注、刻度和面板对齐。打开图例，可以切换到原始尺寸。"],
      ["取文件","查看公开文件","打开可用的绘图脚本和输入表。改用自己的数据前，留意示例是否使用模拟数据。"]
    ],
    browse:"浏览图库", categories:"图型", all:"全部图例", more:"显示更多", download:"下载成图", close:"关闭图例",
    search:"搜索图型或绘图包", empty:"没有匹配的图例。", error:"图库加载失败，请刷新重试。",
    editorial:"多面板组图", editorialIntro:"对齐的基因组轨道、多层注释和共享坐标的组图。",
    showcase:"精选图例", prev:"上一张", next:"下一张", pause:"暂停轮播", play:"播放轮播",
    code:"绘图代码", data:"绘图数据", noCode:"这张图暂缺已核验的公开绘图脚本。",
    noData:"这张图暂缺已核验的公开绘图表。", inlineData:"绘图脚本生成图中使用的模拟输入。", sim:"模拟数据", open:"打开图例",
    publisherImage:"查看出版社原图", viewPaper:"查看论文", source:"来源",
    count:n=>n+" 张图", types:n=>n+" 种图型", zoom:"原始尺寸"
  }
};
const $=id=>document.getElementById(id);
const text=()=>copy[lang];
const search=$("search"), grid=$("grid"), detail=$("detail"), empty=$("empty"), showcase=$("showcase");
const reduce=matchMedia("(prefers-reduced-motion: reduce)");
const hoverable=matchMedia("(hover: hover)");
const pager=$("gallery-pages");
let largeLayout=false;
let sky;
let filteredRows=[], detailRows=[], detailIndex=0;
let lang="en", atlas, categories, featured=[], plates=[], current=0, currentFigure, category="all";
let play=!reduce.matches, onScreen=false, timer, meterAnimation, startPoint, lastSwipe=-Infinity;
try { if (localStorage.getItem("biofigure-atlas-lang")==="zh") lang="zh"; } catch {}
const linkedLanguage=new URLSearchParams(location.search).get("lang");
if(linkedLanguage==="en"||linkedLanguage==="zh")lang=linkedLanguage;
let guideStep=0;
const label=id=>id==="all"?text().all:categories.get(id)[lang];
function node(tag, name, value) {
  const el=document.createElement(tag);
  if(name)el.className=name;
  if(value)el.textContent=value;
  return el;
}
function icon(name) {
  const el=document.createElementNS("http://www.w3.org/2000/svg","svg");
  const use=document.createElementNS("http://www.w3.org/2000/svg","use");
  el.setAttribute("class","icon");el.setAttribute("aria-hidden","true");
  use.setAttribute("href","#i-"+name);el.append(use);
  return el;
}
function setPreviewImage(image, row, large = false) {
  const source = row.thumbnail || row.image;
  if (!source) return;
  image.dataset.figure = row.id;
  image.dataset.thumbnail = source;
  const record = window.biofigureCardPreviews?.figures?.[row.id];
  const generated = record && record[0] === source;
  const offset = large && generated && record[4] ? 4 : 1;
  const url = generated ? "card-previews/" + record[offset] : source;
  const backup = generated && source !== row.image && source !== row.editable?.original ? source : null;
  const width = generated ? record[offset+1] : row.size?.[0];
  const height = generated ? record[offset+2] : row.size?.[1];
  window.biofigurePaintPreview(image,url,backup,width,height);
}
function setLanguage() {
  document.documentElement.lang=lang==="en"?"en":"zh-CN";
  document.title="BioFigure · "+text().title;
  for(const link of [$("editable-abstracts"),$("category-gallery")]){
    if(link)link.search="?view=gallery&lang="+lang;
  }
  document.querySelectorAll("[data-copy]").forEach(el=>{el.textContent=text()[el.dataset.copy];});
  $("language").textContent=lang==="en"?"中文":"English";
  $("language").lang=lang==="en"?"zh-CN":"en";
  search.placeholder=text().search;search.setAttribute("aria-label",text().search);
  $("close").setAttribute("aria-label",text().close);
  $("category-mobile").setAttribute("aria-label",text().categories);
  $("resource-filter").setAttribute("aria-label",text().fileFilter);
  document.querySelector(".layout-controls").setAttribute("aria-label",text().galleryLayout);
  showcase.setAttribute("aria-label",text().showcase);
  $("prev").setAttribute("aria-label",text().prev);$("next").setAttribute("aria-label",text().next);
  $("detail-prev").setAttribute("aria-label",text().prev);
  $("detail-next").setAttribute("aria-label",text().next);
  sky?.translate(lang,text());
  if(!atlas)return;
  $("figure-total").textContent=text().count(atlas.figures.length);
  $("type-total").textContent=text().types(categories.size);
  const thumbs=featured.map((row,i)=>{
    const button=node("button","thumb action");
    button.type="button";button.dataset.index=i;
    button.setAttribute("aria-label",row.chart[lang]);
    button.title=row.chart[lang];
    const image=node("img");image.alt="";image.loading="lazy";setPreviewImage(image,row);
    const caption=node("span","thumb-caption");
    caption.append(node("strong","",row.chart[lang]),node("span","",label(row.category)));
    button.append(image,caption);
    return button;
  });
  $("thumbs").replaceChildren(...thumbs);
  if(featured.length)show(current,0);
  updatePlayback();
  $("plates").replaceChildren(...plates.map(row=>card(row,plates)));
  categoryNav();render();showGuide(guideStep,false);
  if(detail.open && currentFigure)fillDetail(currentFigure);
}
function show(index) {
  current=(index+featured.length)%featured.length;
  const row=featured[current];
  const previous=$("featured-image");
  $("featured-title").textContent=row.chart[lang];
  $("feature-type").textContent=label(row.category)+(row.simulated?" · "+text().sim:"");
  $("feature-position").textContent=(current+1)+" / "+featured.length;
  $("featured").setAttribute("aria-label",text().open+" — "+row.chart[lang]);
  for(const button of $("thumbs").children)
    button.setAttribute("aria-current",String(Number(button.dataset.index)===current));
  if(previous?.dataset.figure===row.id && previous.dataset.thumbnail===(row.thumbnail||row.image))return;
  const stage=$("featured");
  const image=node("img");
  image.id="featured-image";image.alt="";
  if(!previous)image.fetchPriority="high";
  setPreviewImage(image,row,true);
  if(previous)previous.replaceWith(image);
  else stage.prepend(image);
  showcase.style.setProperty("--position",(current+1)/featured.length);

}

function updatePlayback() {
  clearTimeout(timer);
  meterAnimation?.cancel();
  const control=$("autoplay");
  control.setAttribute("aria-pressed",String(play));
  control.setAttribute("aria-label",play?text().pause:text().play);
  control.querySelector("use").setAttribute("href",play?"#i-pause":"#i-play");
  const focused=showcase.contains(document.activeElement)&&document.activeElement!==control;
  const hovered=hoverable.matches&&showcase.matches(":hover")&&!control.matches(":hover");
  if(featured.length && play && onScreen && !document.hidden && !detail.open && !focused && !hovered) {
    if(!reduce.matches){
      meterAnimation=showcase.querySelector(".feature-meter span").animate(
        [{transform:"scaleX(0)"},{transform:"scaleX(1)"}],{duration:4800,fill:"both"}
      );
    }
    timer=setTimeout(()=>{show(current+1,1);updatePlayback();},4800);
  }
}
function manual(index,direction) {
  show(index,direction);
  updatePlayback();
}
function categoryNav() {
  const choices=["all",...categories.keys()];
  $("category-nav").replaceChildren(...choices.map(id=>{
    const button=node("button","action",label(id));button.type="button";button.dataset.category=id;
    button.setAttribute("aria-pressed",String(id===category));return button;
  }));
  $("category-mobile").replaceChildren(...choices.map(id=>new Option(label(id),id,false,id===category)));
}
function chooseCategory(id) {
  category=id;
  if(id==="graphical-abstracts")$("resource-filter").selectedIndex=0;
  resetCatalogPage();
  $("category-mobile").value=id;
  for(const button of $("category-nav").querySelectorAll("button"))
    button.setAttribute("aria-pressed",String(button.dataset.category===id));
  render({motion:true});
  if($("catalog").getBoundingClientRect().top<0)$("catalog").scrollIntoView();
}
function showGuide(index,motion=true) {
  guideStep=index;
  const steps=text().guideSteps;
  document.querySelectorAll("[data-guide]").forEach((button,i)=>{
    button.textContent=steps[i][0];
    button.setAttribute("aria-pressed",String(index===i));
  });
  $("guide-step-title").textContent=steps[index][1];
  $("guide-step-copy").textContent=steps[index][2];
  const links=$("guide-links");
  links.replaceChildren();
  if(index===0){
    for(const id of ["heatmap","genome","scatter"]){
      const button=node("button","guide-chip action",label(id));
      button.type="button";
      button.addEventListener("click",()=>{
        search.value="";
        chooseCategory(id);
        $("catalog").scrollIntoView();
        search.focus({preventScroll:true});
      });
      links.append(button);
    }
  }else{
    const row=index===1?featured[1]:featured[0];
    const button=node("button","guide-chip action",index===1?text().inspect:text().reviewFiles);
    button.type="button";
    button.addEventListener("click",()=>openDetail(row,featured));
    links.append(button);
  }
  if(motion&&!reduce.matches){
    const panel=$("guide-panel");
    panel.getAnimations().forEach(animation=>animation.cancel());
    panel.animate([{opacity:.42,transform:"translateX(14px)"},{opacity:1,transform:"none"}],
      {duration:290,easing:"cubic-bezier(.16,1,.3,1)"});
  }
}
document.querySelector(".guide-choices").addEventListener("click",event=>{
  const step=event.target.closest("[data-guide]");
  if(atlas&&step)showGuide(Number(step.dataset.guide));
});
function packageTags(packages) {
  return packages.map(name=>node("span","package",name));
}
function card(row, source, eager=false) {
  const button=node("button","card action");button.type="button";
  const media=node("span","card-media");
  if(row.thumbnail||row.image){
    const image=node("img");image.alt="";image.loading=eager?"eager":"lazy";setPreviewImage(image,row,largeLayout && !source);
    media.append(image);
  }else{
    media.append(node("span","publisher-note",row.intro[lang]));
  }
  const packages=node("span","package-list");
  packages.append(...packageTags(row.packages));
  button.append(media,node("strong","",row.chart[lang]),packages);
  button.addEventListener("click",()=>openDetail(row,source??filteredRows));
  const entry=node("article","figure-entry");
  entry.dataset.figureId=row.id;
  entry.append(button);
  return entry;
}
let touchCard;
document.addEventListener("pointerdown",event=>{
  if(event.pointerType!=="touch"||!event.isPrimary)return;
  touchCard=event.target.closest(".figure-entry > .card");
  touchCard?.classList.add("is-touch-pressed");
});
function clearTouchCard(event) {
  if(event.pointerType!=="touch"||!event.isPrimary)return;
  touchCard?.classList.remove("is-touch-pressed");
  touchCard=undefined;
}
document.addEventListener("pointerup",clearTouchCard);
document.addEventListener("pointercancel",clearTouchCard);

function catalogURL(page) {
  const url=galleryPages.pageURL(page);
  for(const [key,value] of [["type",category==="all"?"":category],["q",search.value.trim()],["files",$("resource-filter").value==="all"?"":$("resource-filter").value]]){
    if(value)url.searchParams.set(key,value);else url.searchParams.delete(key);
  }
  url.searchParams.delete("figure");
  url.hash="catalog";
  return url;
}
function resetCatalogPage(){
  const url=catalogURL(1);
  history.replaceState(history.state,"",url);
}
function readCatalogFilters(){
  const params=new URLSearchParams(location.search);
  search.value=params.get("q")||"";
  const select=$("resource-filter"), value=params.get("files");
  select.value=Array.from(select.options).some(option=>option.value===value)?value:"all";
}
function render() {
  $("category-gallery").hidden=category!=="graphical-abstracts";
  const words=search.value.trim().toLowerCase().split(/\s+/).filter(Boolean);
  const fileFilter=$("resource-filter").value;
  const rows=filteredRows=atlas.figures.filter(row=>{
    if(category!=="all"&&!row.categories.includes(category))return false;
    if((fileFilter==="code"||fileFilter==="both")&&!row.resources.code.length)return false;
    if((fileFilter==="data"||fileFilter==="both")&&!row.resources.data.length)return false;
    if(!words.length)return true;
    const ref=row.reference;
    const metadata=ref?[ref.doi,ref.credit,String(ref.year),...ref.tags]:[];
    const terms=[row.id,row.title.en,row.title.zh,row.chart.en,row.chart.zh,...row.packages,...metadata,
      row.batch, row.method_id, ...(row.keywords||[]), row.source?.paper_author, row.source?.journal,
      row.source?.paper_panel, row.source?.doi,
      ...row.categories.flatMap(id=>Object.values(categories.get(id)))].join(" ").toLowerCase();
    return words.every(word=>terms.includes(word));
  });
  const gridTop=grid.getBoundingClientRect().top;
  const entering=location.hash==="#catalog"||(gridTop>=0&&gridTop<innerHeight);
  const {start,end}=galleryPages.range(rows.length);
  const next=rows.slice(start,end).map((row,i)=>card(row,null,entering&&i<3));
  grid.replaceChildren(...next);
  $("catalog-title").textContent=label(category);
  $("result-count").textContent=text().count(rows.length);
  empty.hidden=Boolean(rows.length);empty.textContent=text().empty;
  galleryPages.draw(pager,rows.length,lang,catalogURL);
}
// Verify published downloads while preserving the file name and file:// fallback.
function bindPublishedFile(link, hash) {
  link.onclick = null;
  const managed = location.protocol !== "file:" && link.origin === location.origin &&
      link.getAttribute("href")?.startsWith("resources/files/" + hash + "/");
  if (!link.hasAttribute("download") || !/^[0-9a-f]{64}$/.test(hash || "") ||
      !managed && !/^https:\/\/raw\.githubusercontent\.com\/Woyekun-cell\/BioFigure\/[0-9a-f]{40}\/Gallery\//.test(link.href)) return;
  const href = link.href, filename = link.download;
  let pending = false;
  link.onclick = async event => {
    if (event.button || event.ctrlKey || event.metaKey || event.shiftKey || event.altKey) return;
    event.preventDefault();
    if (pending) return;
    pending = true;
    try {
      const response = await fetch(href, {credentials: "omit", referrerPolicy: "no-referrer"});
      if (!response.ok) throw new Error("HTTP " + response.status);
      const bytes = await response.arrayBuffer();
      const digest = new Uint8Array(await crypto.subtle.digest("SHA-256",bytes));
      if (Array.from(digest,b=>b.toString(16).padStart(2,"0")).join("") !== hash)
        throw new Error("SHA-256 mismatch");
      const objectUrl = URL.createObjectURL(new Blob([bytes],{type:"application/octet-stream"}));
      const save = document.createElement("a");
      save.href = objectUrl;
      save.download = filename;
      document.body.append(save);
      save.click();
      save.remove();
      setTimeout(()=>URL.revokeObjectURL(objectUrl),60000);
    } catch (error) {
      alert((lang==="zh"?"下载或校验失败，请重试。":"Download or verification failed. Please retry. ") + error.message);
    } finally { pending = false; }
  };
}

function resources(kind,items) {
  const target=$("detail-"+kind);
  if(!items.length) {
    target.replaceChildren(node("p","",kind==="code"?text().noCode:text().noData));return;
  }
  const list=node("ul");
  let prefix=[];
  if(kind==="data"&&items.length>1){
    const names=items.map(item=>item.name.split("_"));
    prefix=names[0].slice(0,-1);
    while(prefix.length&&!names.every(name=>name.slice(0,prefix.length).join("_")===prefix.join("_")))
      prefix.pop();
  }
  for(const item of items) {
    const short=item.name.split("_").slice(prefix.length).join("_").replace(/_20\d{6}(?=\.)/,"");
    const link=node("a","",short||item.name);link.href=item.url;link.title=item.name;
    if(item.origin==="github"){link.target="_blank";link.rel="noopener";link.append(icon("link"));}
    else{link.download=item.name;link.append(icon("down"));}
    bindPublishedFile(link,item.sha256);
    const li=node("li");li.append(link);list.append(li);
  }
  target.replaceChildren(list);
}
function publisherLink(url,label) {
  const link=node("a","",label);
  link.href=url;link.target="_blank";link.rel="noopener noreferrer";
  return link;
}
function appendEditableLinks(source,row,vector) {
  const base=new URL("./",document.baseURI);
  const studio=new URL("figures/graphical-abstracts/",base);
  const resolve=value=>{
    if(typeof value!=="string"||!value.trim())return null;
    try{
      const url=new URL(value,base);
      return ["https:","http:"].includes(url.protocol) ? url : null;
    }catch{return null;}
  };
  const svg=resolve(vector.svg);
  if(!svg)return;
  const inGallery=url=>url.origin===base.origin && url.pathname.startsWith(base.pathname);
  const explicit=resolve(vector.viewer)||resolve(vector.review);
  const oldStudio=new URL("review/graphical-abstracts/",base);
  const shared=!explicit || [studio.pathname,oldStudio.pathname].includes(explicit.pathname)&&explicit.origin===studio.origin;
  let preview=explicit||svg;
  if(shared&&inGallery(svg)){
    studio.searchParams.set("view","figure");
    studio.searchParams.set("lang",lang);
    studio.hash=/^ga-\d+$/i.test(row.id)?row.id.toUpperCase():row.id;
    preview=studio;
  }
  const zh=lang==="zh";
  const links=node("p");
  links.append(publisherLink(preview.href,zh?"打开可编辑图":"Open editable figure"));
  function addFile(url,ext,label){
    if(!url)return;
    const a=node("a","",label);
    a.href=url.href;a.download=row.id+"."+ext;
    links.append(" · ",a);
  }
  const mixed=vector.kind==="mixed";
  addFile(svg,"svg",mixed?(zh?"下载含原始观测图层的 SVG":"Download editable SVG with original image fields"):(zh?"下载可编辑 SVG":"Download editable SVG"));
  addFile(resolve(vector.pptx),"pptx",zh?"下载可编辑 PPTX":"Download editable PPTX");
  addFile(resolve(vector.drawio),"drawio",zh?"下载 draw.io 源文件":"Download draw.io source");
  const attribution=resolve(vector.attribution);
  if(attribution)links.append(" · ",publisherLink(attribution.href,zh?"署名与改编说明":"Attribution and changes"));
  source.append(links);
}
function fillDetail(row) {
  const ref=row.reference;
  const imageLabel=ref?.version==="author-manuscript"?(lang==="zh"?"查看作者稿原图":"View author manuscript image"):text().publisherImage;
  const currentImage=$("detail-image") || $("detail-initial-image");
  const figure=$("detail-figure");
  const zoom=$("detail-zoom");
  const thumbnail=row.thumbnail||row.image;
  const originalUrl=row.editable?.original||row.image;
  zoom.hidden=!thumbnail;
  if(!thumbnail){
    figure.classList.remove("actual-size");
    figure.removeAttribute("tabindex");
    zoom.disabled=true;
    zoom.setAttribute("aria-pressed","false");
    figure.replaceChildren();
    if(ref?.original){
      const original=publisherLink(ref.original,imageLabel);
      original.className="secondary action";
      original.append(icon("link"));
      figure.append(original);
    }
  } else if(currentImage?.dataset.figure===row.id && currentImage.dataset.thumbnail===thumbnail &&
            currentImage.dataset.originalUrl===(originalUrl||"")) {
    currentImage.alt=row.chart[lang];
  } else {
    // Keep the already displayed shared-link image when the catalog becomes available.
    const reuse=currentImage?.id==="detail-initial-image" && currentImage.dataset.figure===row.id &&
      currentImage.dataset.thumbnail===thumbnail;
    const preview=reuse ? currentImage : node("img");
    preview.id="detail-image";preview.alt=row.chart[lang];
    preview.dataset.originalUrl=originalUrl||"";
    preview.fetchPriority="high";
    setPreviewImage(preview,row,true);
    figure.classList.remove("actual-size");
    figure.removeAttribute("tabindex");
    figure.scrollTo(0,0);
    zoom.disabled=!originalUrl;
    zoom.querySelector("span").textContent=text().zoom;
    zoom.removeAttribute("aria-busy");
    zoom.setAttribute("aria-pressed","false");
    if(!reuse)figure.replaceChildren(preview);
  }
  $("detail-title").textContent=row.chart[lang];
  $("detail-packages").replaceChildren(...packageTags(row.packages));
  const description=row.intro[lang];
  $("detail-intro").textContent=row.simulated&&!/simulat|模拟/i.test(description)?text().sim+". "+description:description;
  const download=$("download");
  download.hidden=Boolean(ref&&!row.image);
  download.href=ref?ref.original:(row.pdf||row.image);
  download.querySelector("span").textContent=ref?imageLabel:(row.png ? (lang==="zh"?"下载 PDF":"Download PDF") : text().download);
  download.querySelector("use").setAttribute("href",ref?"#i-link":"#i-down");
  if(ref){
    download.removeAttribute("download");
    download.target="_blank";download.rel="noopener noreferrer";
  }else{
    download.download=row.png ? row.pdf.split("/").at(-1) : row.id+(row.pdf?".pdf":".webp");
    download.removeAttribute("target");download.removeAttribute("rel");
  }
  $("detail-code").closest("section").hidden=Boolean(ref);
  $("detail-data").closest("section").hidden=Boolean(ref);
  const source=$("detail-source");
  const downloads=$("detail-downloads");
  const copy=downloads.parentElement;
  copy.classList.toggle("plot-files",Boolean(row.png));
  bindPublishedFile(download,row.pdf_sha256);
  downloads.replaceChildren(download);
  if(row.png){
    const png=node("a","secondary action",lang==="zh"?"下载 PNG":"Download PNG");
    png.href=row.png.url;
    png.download=row.png.name;
    bindPublishedFile(png,row.png.sha256);
    png.append(icon("down"));
    downloads.append(png);
  }
  const size=row.png && row.size;
  if(size?.[0] && size[1])figure.style.setProperty("--plot-ratio",size[0]+" / "+size[1]);
  else figure.style.removeProperty("--plot-ratio");
  // Keep keyboard order identical to the visual order, including after switching cards.
  if(row.png)copy.append(source);
  else downloads.before(source);
  const vector=row.editable;
  source.replaceChildren();
  source.hidden=!ref&&!vector?.svg;
  if(ref){
    const credit=node("p","",ref.credit+" · "+ref.journal+" · "+ref.year);
    const sources=node("p");
    sources.append(publisherLink(ref.paper,text().viewPaper));
    if(ref.license){
      const license=ref.license.split("/").at(-3).toUpperCase();
      sources.append(" · ",publisherLink(ref.license,"CC "+license+" 4.0"));
    }
    source.replaceChildren(node("h3","",text().source),credit,sources);
  }
  if(vector?.svg){
    appendEditableLinks(source,row,vector);
    source.hidden=!source.childElementCount;
  }
  if(row.png && row.source?.figure_url){
    const paper=row.source;
    const credit=publisherLink(paper.figure_url,
      paper.paper_author+" · "+paper.journal+" · "+paper.paper_panel);
    credit.append(icon("link"));
    const citation=node("p");
    citation.append(credit);
    source.append(citation);
    source.hidden=false;
  }
  const data=row.resources.data;
  $("data-title").textContent=data.length&&data.every(item=>item.origin==="synthetic")?
    text().data+" · "+text().sim:text().data;
  resources("code",row.resources.code);
  if(row.data_in_code&&!data.length)$("detail-data").replaceChildren(node("p","",text().inlineData));
  else resources("data",data);
}
function showDetail(index) {
  detailIndex=(index+detailRows.length)%detailRows.length;
  currentFigure=detailRows[detailIndex];
  $("detail-position").textContent=(detailIndex+1)+" / "+detailRows.length;
  $("detail-prev").disabled=$("detail-next").disabled=detailRows.length<2;
  fillDetail(currentFigure);

}
function openDetail(row, source) {
  detailRows=source;
  showDetail(detailRows.indexOf(row));
  if(!detail.open)detail.showModal();
  detail.scrollTop=0;
  updatePlayback();
}
$("language").addEventListener("click",()=>{
  lang=lang==="en"?"zh":"en";try{localStorage.setItem("biofigure-atlas-lang",lang);}catch{}
  const url=new URL(location.href);
  if(url.searchParams.has("lang")){
    url.searchParams.set("lang",lang);
    history.replaceState(history.state,"",url);
  }
  setLanguage();
});
$("category-nav").addEventListener("click",event=>{
  const button=event.target.closest("button[data-category]");if(button)chooseCategory(button.dataset.category);
});
$("category-mobile").addEventListener("change",event=>chooseCategory(event.target.value));
$("resource-filter").addEventListener("change",()=>{if(atlas){resetCatalogPage();render();}});
function setGalleryLayout(large) {
  if(largeLayout===large)return;
  largeLayout=large;
  grid.classList.toggle("large-grid",large);
  $("layout-grid").setAttribute("aria-pressed",String(!large));
  $("layout-large").setAttribute("aria-pressed",String(large));
  for (const [index,entry] of Array.from(grid.children).entries()) {
    const image=entry.querySelector("img"), row=filteredRows[galleryPages.range(filteredRows.length).start+index];
    if (image && row && entry.dataset.figureId===row.id) setPreviewImage(image,row,large);
  }
}
$("layout-grid").addEventListener("click",()=>setGalleryLayout(false));
$("layout-large").addEventListener("click",()=>setGalleryLayout(true));

search.addEventListener("input",()=>{if(atlas){resetCatalogPage();render();}});
galleryPages.navigate(pager,$("catalog-title"),render);
window.addEventListener("popstate",()=>{
  if(!atlas)return;
  const type=new URLSearchParams(location.search).get("type");
  category=categories.has(type)?type:"all";
  readCatalogFilters();categoryNav();render();
});
$("close").addEventListener("click",()=>detail.close());
// Older browsers retain light dismissal when the gesture starts on the backdrop.
if (!("closedBy" in HTMLDialogElement.prototype)) {
  for(const dialog of [detail]){
    let beganOnBackdrop=false;
    dialog.addEventListener("pointerdown",event=>{beganOnBackdrop=event.target===dialog;});
    dialog.addEventListener("click",event=>{
      if(beganOnBackdrop&&event.target===dialog)dialog.close();
      beganOnBackdrop=false;
    });
  }
}
$("detail-prev").addEventListener("click",()=>showDetail(detailIndex-1));
$("detail-next").addEventListener("click",()=>showDetail(detailIndex+1));
let zoomSequence=0;
const originalLoads=new WeakMap();
$("detail-zoom").addEventListener("click",async()=>{
  const ticket=++zoomSequence;
  const figure=$("detail-figure"), zoom=$("detail-zoom"), preview=$("detail-image");
  if(!preview)return;
  const enlarge=zoom.getAttribute("aria-pressed")!=="true";
  zoom.setAttribute("aria-pressed",String(enlarge));
  zoom.querySelector("span").textContent=text().zoom;
  if(!enlarge){
    zoom.removeAttribute("aria-busy");
    figure.classList.remove("actual-size");figure.removeAttribute("tabindex");figure.scrollTo(0,0);
    return;
  }
  if(!preview.dataset.original){
    zoom.setAttribute("aria-busy","true");
    let loading=originalLoads.get(preview);
    if(!loading){
      const original=new Image();
      original.src=preview.dataset.originalUrl;
      loading=original.decode().then(()=>original);
      originalLoads.set(preview,loading);
    }
    let full;
    try{full=await loading;}catch{
      originalLoads.delete(preview);
      if(ticket===zoomSequence && preview.isConnected){
        zoom.removeAttribute("aria-busy");zoom.setAttribute("aria-pressed","false");
        zoom.querySelector("span").textContent=lang==="zh"?"重试原图":"Retry original";
      }
      return;
    }
    if(ticket!==zoomSequence || !detail.open || !preview.isConnected)return;
    full.id=preview.id;full.dataset.figure=preview.dataset.figure;full.dataset.original="true";full.alt=preview.alt;
    full.dataset.originalUrl=preview.dataset.originalUrl;
    full.dataset.thumbnail=preview.dataset.thumbnail;
    figure.querySelector(".retry-preview")?.remove();
    preview.replaceWith(full);
    zoom.removeAttribute("aria-busy");
  }
  figure.classList.add("actual-size");figure.tabIndex=0;
});
detail.addEventListener("keydown",event=>{
  if(!currentFigure)return;
  if(event.altKey||event.metaKey||event.ctrlKey||$("detail-figure").classList.contains("actual-size")||detailRows.length<2)return;
  const direction=event.key==="ArrowRight"?1:event.key==="ArrowLeft"?-1:0;
  if(direction){event.preventDefault();showDetail(detailIndex+direction);}
});
detail.addEventListener("close",()=>{
  if(!detail.open)$("detail-figure").replaceChildren();
  updatePlayback();
});
$("prev").addEventListener("click",()=>manual(current-1,-1));
$("next").addEventListener("click",()=>manual(current+1,1));
$("autoplay").addEventListener("click",()=>{play=!play;updatePlayback();});
$("thumbs").addEventListener("click",event=>{
  const button=event.target.closest("button[data-index]");
  if(button){const index=Number(button.dataset.index);manual(index,Math.sign(index-current));}
});
$("featured").addEventListener("click",()=>{
  if(performance.now()-lastSwipe>350)openDetail(featured[current],featured);
});
showcase.addEventListener("keydown",event=>{
  const direction=event.key==="ArrowRight"?1:event.key==="ArrowLeft"?-1:0;
  if(direction){event.preventDefault();manual(current+direction,direction);}
});
for(const event of ["pointerenter","pointerleave","focusin"])
  showcase.addEventListener(event,updatePlayback);
showcase.addEventListener("focusout",()=>setTimeout(updatePlayback,0));
for(const event of ["pointerenter","pointerleave"])
  $("autoplay").addEventListener(event,updatePlayback);
$("featured").addEventListener("pointerdown",event=>{
  if(event.pointerType==="touch")startPoint=[event.clientX,event.clientY];
});
$("featured").addEventListener("pointercancel",()=>{startPoint=null;});
$("featured").addEventListener("pointerup",event=>{
  if(!startPoint)return;
  const [x,y]=startPoint;startPoint=null;
  const dx=event.clientX-x,dy=event.clientY-y;
  if(Math.abs(dx)>45&&Math.abs(dx)>Math.abs(dy)*1.5){
    const direction=-Math.sign(dx);manual(current+direction,direction);
    lastSwipe=performance.now();
  }
});
const heroSurface=document.querySelector(".upper");
const finePointer=matchMedia("(hover: hover) and (pointer: fine)");
heroSurface.addEventListener("pointermove",event=>{
  if(reduce.matches||!finePointer.matches||event.pointerType==="touch")return;
  const rect=heroSurface.getBoundingClientRect();
  heroSurface.style.setProperty("--light-x",`${event.clientX-rect.left}px`);
  heroSurface.style.setProperty("--light-y",`${event.clientY-rect.top}px`);
  heroSurface.classList.add("is-lit");
},{passive:true});
heroSurface.addEventListener("pointerleave",()=>heroSurface.classList.remove("is-lit"));
document.addEventListener("visibilitychange",updatePlayback);
reduce.addEventListener("change",()=>{
  if(reduce.matches){
    play=false;
    heroSurface.classList.remove("is-lit");
    document.getAnimations().forEach(animation=>animation.cancel());
  }
  updatePlayback();
});
new IntersectionObserver(([entry])=>{onScreen=entry.isIntersecting;updatePlayback();},{threshold:.35}).observe(showcase);
setLanguage();
const initialParams=new URLSearchParams(location.search);
let pendingFigure=initialParams.get("figure"), skyRows=[];
function mountCatalog(data) {
    const initial=!atlas;
    atlas=data;
    categories=new Map(atlas.categories.map(item=>[item.id,item.label]));
    const byId=new Map(atlas.figures.map(row=>[row.id,row]));
    const settings=window.biofigureShowcase;
    function curatedRows(key, count, fallback) {
      const ids=settings?.[key];
      if(!Array.isArray(ids)||ids.length!==count||new Set(ids).size!==count||ids.some(id=>!byId.has(id))){
        return fallback.map(id=>byId.get(id)).filter(Boolean).slice(0,count);
      }
      return ids.map(id=>byId.get(id));
    }
    featured=curatedRows("featured",5,atlas.featured);
    plates=atlas.editorial.map(id=>byId.get(id)).filter(Boolean);
    skyRows=curatedRows("sky",6,[...atlas.editorial,...atlas.featured.slice(0,3)]);
    if(sky)sky.setRows(skyRows);
    else sky=window.createAtlasSky({
      rows:skyRows,
      setPreviewImage,
      open:row=>openDetail(row,skyRows),
      overlayOpen:()=>detail.open,
      reduced:reduce,
    });
    $("inventory").hidden=false;
    showcase.hidden=!featured.length;
    $("editorial").hidden=!plates.length;
    current=featured.length?current%featured.length:0;
    if(window.biofigureDismissedFigure===pendingFigure)pendingFigure=null;
    const directFigure=byId.get(pendingFigure), requestedType=initialParams.get("type");
    if(initial)readCatalogFilters();
    if(initial&&categories.has(requestedType))category=requestedType;
    else if(directFigure)category=directFigure.category;
    else if(!categories.has(category))category="all";
    if(detail.classList.contains("initial-detail")){
      detail.classList.remove("initial-detail");
      if(!directFigure && detail.open)detail.close();
    }
    if(detail.open && currentFigure) {
      const active=byId.get(currentFigure.id);
      if(active){
        detailRows=detailRows.map(row=>byId.get(row.id)).filter(Boolean);
        currentFigure=active;detailIndex=detailRows.indexOf(active);
      }else detail.close();
    }
    setLanguage();
    if(directFigure){
      pendingFigure=null;
      const selection=filteredRows.includes(directFigure)?filteredRows:[directFigure];
      openDetail(directFigure,selection);
      detail.addEventListener("close",()=>search.focus({preventScroll:true}),{once:true});
    }
    // A short, one-time entrance based on the React Bits Animated Content pattern.
    if(initial&&!reduce.matches&&window.anime){
      const {createTimeline,stagger}=window.anime;
      const entrance=createTimeline()
        .add(".hero-line", {y:[24,0],opacity:[.15,1],duration:660,delay:stagger(105)},0)
        .add(".hero-intro, .hero-actions, .inventory",{y:[12,0],opacity:[.5,1],duration:430,delay:stagger(60)},225);
      reduce.addEventListener("change",()=>{if(reduce.matches)entrance.revert();});
    }
}

async function startPublicAtlas(){
  // Older exported galleries may still contain their own embedded catalog.
  const snapshot=$("atlas-data")?.textContent.trim();
  if(snapshot){
    try{mountCatalog(JSON.parse(snapshot));}catch(error){console.warn("Invalid embedded catalog.",error);}
  }
  try{
    const current=await window.biofigureCatalogReady || (!atlas && await window.biofigureOfflineCatalog?.());
    if(current && ["figures","categories","featured","editorial"].every(key=>Array.isArray(current[key]))){
      mountCatalog(current);
      if(!snapshot)$("atlas-data").textContent=JSON.stringify(current);
    }
  }catch(error){console.warn("Could not open the figure catalog.",error);}
  if(!atlas){
    if(detail.classList.contains("initial-detail") && detail.open)detail.close();
    empty.textContent=text().error;empty.hidden=false;
  }
}
startPublicAtlas();
