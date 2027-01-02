// Shared by the atlas, the editable collection, and their first-paint previews.
window.galleryPages = (() => {
  const size = 12;

  function pageForIndex(index) { return 1 + Math.floor(Math.max(0,index) / size); }

  function range(count) {
    const total = Math.max(1, Math.ceil(count / size));
    const raw = new URLSearchParams(location.search).get('page') || '';
    const page = Math.min(total, /^\d+$/.test(raw) ? Math.max(1, Number(raw)) : 1);
    return {page, total, start: (page - 1) * size, end: page * size};
  }

  function draw(nav, count, lang, makeURL) {
    const {page, total} = range(count);
    nav.hidden = total < 2;
    nav.replaceChildren();
    if (nav.hidden) return;
    const zh = lang === 'zh';
    nav.setAttribute('aria-label', zh ? '图库分页' : 'Gallery pages');
    function item(number, text, label, disabled = false) {
      const el = document.createElement(disabled || number === page ? 'span' : 'a');
      el.textContent = text;
      el.setAttribute('aria-label', label);
      if (disabled) el.setAttribute('aria-disabled', 'true');
      else if (number === page) el.setAttribute('aria-current', 'page');
      else el.href = makeURL(number);
      nav.append(el);
    }
    item(page - 1, '‹', zh ? '上一页' : 'Previous page', page === 1);
    let previous = 0;
    for (let n = 1; n <= total; n++) {
      if (total > 5 && n !== 1 && n !== total && Math.abs(n - page) > 1) continue;
      if (n - previous > 1) {
        const gap = document.createElement('span');
        gap.className = 'page-gap';
        gap.setAttribute('aria-hidden', 'true');
        gap.textContent = '…';
        nav.append(gap);
      }
      item(n, String(n), zh ? '第 ' + n + ' 页' : 'Page ' + n);
      previous = n;
    }
    item(page + 1, '›', zh ? '下一页' : 'Next page', page === total);
  }

  function pageURL(number) {
    const url = new URL(location.href);
    if (number === 1) url.searchParams.delete('page');
    else url.searchParams.set('page', number);
    return url;
  }

  function navigate(nav, heading, update) {
    nav.addEventListener('click', event => {
      const link = event.target.closest('a[href]');
      if (!link || event.button || event.metaKey || event.ctrlKey || event.shiftKey || event.altKey) return;
      event.preventDefault();
      history.pushState(null, '', link.href);
      update();
      heading.focus({preventScroll:true});
      heading.scrollIntoView({block:'start',behavior:'instant'});
    });
  }
  return {range, pageForIndex, draw, pageURL, navigate};
})();
