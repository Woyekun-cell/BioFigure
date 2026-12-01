(() => {
  const demo = document.getElementById('library-showcase');
  const screen = document.getElementById('library-screen');
  const bench = document.getElementById('library-workbench');
  const grid = document.getElementById('library-figures');
  const hint = document.getElementById('library-hint');
  const action = document.getElementById('library-action');
  const status = document.getElementById('library-status');
  const controls = [...demo.querySelectorAll('[data-mode]')];
  const figures = [
    ['9e9bc6a036287e23582b', 'Subgroup forest plot', '亚组森林图'],
    ['85784c8df20048d785ee', 'Raincloud plot', '云雨图'],
    ['62e26782ffd7e5b3b5b8', 'Volcano plot', '火山图'],
    ['f2fc2753b9e13a95ae39', 'Waterfall plot', '瀑布图']
  ];
  const hints = {
    star: ['Star a figure, then show just your favorites.', '点星收藏图卡，再筛选出收藏夹。'],
    compare: ['Select two figures to inspect side by side.', '选两张图，并排看它们的布局和图层。'],
    import: ['Try adding the waterfall plot to this demo gallery.', '把示例瀑布图导入演示图库。'],
    manage: ['Remove a figure from this demo gallery, or restore it.', '试着移出一张图，再从已移出列表恢复。']
  };
  const starred = new Set([figures[1][0]]);
  const selected = new Set();
  const removed = new Set();
  let mode = 'overview', onlyStars = false, comparing = false, showRemoved = false, imported = false;
  const t = (en, zh) => document.documentElement.lang.startsWith('zh') ? zh : en;
  function setAction(label, pressed) {
    action.textContent = label;
    action.hidden = false;
    if (typeof pressed === 'boolean') action.setAttribute('aria-pressed', String(pressed));
  }
  function render() {
    screen.src = t('assets/library-en.webp', 'assets/library-zh.webp');
    const overview = mode === 'overview';
    screen.hidden = !overview;
    bench.hidden = overview;
    controls.forEach(button => button.setAttribute('aria-pressed', String(button.dataset.mode === mode)));
    if (overview) return;
    hint.textContent = t(...hints[mode]);
    action.hidden = true;
    action.disabled = false;
    action.removeAttribute('aria-pressed');
    if (mode === 'star') setAction(t('Starred only', '只看星标'), onlyStars);
    if (mode === 'manage') setAction(showRemoved ? t('Back to gallery', '返回图库') : t('Removed figures', '已移出的图卡') + ' (' + removed.size + ')', showRemoved);
    if (mode === 'compare') {
      setAction(comparing ? t('Choose again', '重新选择') : t('Compare', '并排对比') + ' (' + selected.size + '/2)', comparing);
      action.disabled = selected.size !== 2 && !comparing;
    }
    if (mode === 'import') {
      setAction(imported ? t('Waterfall plot added', '已导入瀑布图') : t('Import example', '导入示例'));
      action.disabled = imported;
    }
    grid.replaceChildren();
    const visible = figures.slice(0, imported ? 4 : 3).filter(([id]) => {
      if (removed.has(id) !== (mode === 'manage' && showRemoved)) return false;
      if (mode === 'star' && onlyStars) return starred.has(id);
      return !(mode === 'compare' && comparing) || selected.has(id);
    });
    for (const [id, en, zh] of visible) {
      const card = document.createElement('div');
      card.className = 'library-figure';
      const image = document.createElement('img');
      image.src = '../assets/' + id + (comparing && mode === 'compare' ? '.webp' : '-preview.webp');
      image.alt = '';
      const name = document.createElement('strong');
      name.textContent = t(en, zh);
      card.append(image, name);
      if (mode === 'star' || mode === 'manage' || (mode === 'compare' && !comparing)) {
        const button = document.createElement('button');
        button.type = 'button';
        button.dataset.id = id;
        if (mode === 'star') {
          button.textContent = starred.has(id) ? t('★ Starred', '★ 已收藏') : t('☆ Star', '☆ 收藏');
          button.setAttribute('aria-pressed', String(starred.has(id)));
        } else if (mode === 'manage') {
          button.textContent = showRemoved ? t('Restore', '恢复') : t('Remove', '移出');
        } else {
          button.textContent = selected.has(id) ? t('Selected', '已选择') : t('Select', '选择');
          button.disabled = !selected.has(id) && selected.size === 2;
          button.setAttribute('aria-pressed', String(selected.has(id)));
          card.classList.toggle('selected', selected.has(id));
        }
        button.setAttribute('aria-label', button.textContent + ' · ' + name.textContent);
        card.append(button);
      }
      grid.append(card);
    }
    status.textContent = visible.length ? '' : mode === 'star' && onlyStars ? t('No starred figures yet.', '还没有收藏的图。') : mode === 'manage' && showRemoved ? t('No figures removed.', '还没有移出的图。') : t('Your demo gallery is empty.', '演示图库暂无图卡。');
  }
  controls.forEach(button => button.addEventListener('click', () => {
    if (mode === button.dataset.mode) return;
    mode = button.dataset.mode;
    render();
    const surface = bench.parentElement;
    surface.classList.remove('library-enter');
    void surface.offsetWidth;
    surface.classList.add('library-enter');
  }));
  grid.addEventListener('click', event => {
    const button = event.target.closest('button[data-id]');
    if (!button) return;
    const id = button.dataset.id;
    if (mode === 'star') {
      if (starred.has(id)) starred.delete(id); else starred.add(id);
    } else if (mode === 'compare') {
      if (selected.has(id)) selected.delete(id); else if (selected.size < 2) selected.add(id);
    } else if (mode === 'manage') {
      if (showRemoved) removed.delete(id);
      else { removed.add(id); selected.delete(id); comparing = false; }
    }
    render();
    const next = grid.querySelector('button[data-id="' + id + '"]') || grid.querySelector('button') || action;
    next.focus({preventScroll:true});
  });
  action.addEventListener('click', () => {
    if (mode === 'star') onlyStars = !onlyStars;
    if (mode === 'compare') comparing = !comparing;
    if (mode === 'manage') showRemoved = !showRemoved;
    if (mode === 'import') imported = true;
    render();
    if (mode === 'import') status.textContent = t('Waterfall plot added to the demo gallery.', '瀑布图已加入演示图库。');
  });
  new MutationObserver(render).observe(document.documentElement, {attributes:true,attributeFilter:['lang']});
  render();
})();
