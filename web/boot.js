byId('brand').insertAdjacentHTML('afterbegin',brandSymbol);
for (const el of document.querySelectorAll('[data-icon]')) el.outerHTML = icon(el.dataset.icon,17);
for (const key of ['conversion','materials','review','dispatch','inventory']) {
  const p = pages.get(key);
  const button = document.createElement('button');
  button.dataset.section = key;
  button.innerHTML = icon(p.icon,18) + p.title;
  button.onclick = () => { if (key !== current) choose(key); };
  byId('views').append(button);
}
bind('print', () => window.print());
bind('export', () => {
  const page = pages.get(current);
  if (page.exportMenu) return page.exportMenu();
  const rows = page.report();
  if (rows) previewFile('PackLedger-' + page.title + '.csv',csv(rows),'text/csv');
});
bind('close', () => modal.close());
modal.addEventListener('click', ev => {
  if (ev.target !== modal) return;
  const bounds = modal.getBoundingClientRect();
  if (ev.clientX < bounds.left || ev.clientX > bounds.right || ev.clientY < bounds.top || ev.clientY > bounds.bottom) modal.close();
});
bind('about', () => {
  showDialog('关于 PackLedger', '<p>PackLedger 用 MoonBit 在浏览器里换算包装、核对表格。内置的订单和库存都是虚构的。登记和冲销只改当前底稿，不会向仓库发指令或扣减库存。</p><p>工作台不会自动保存。要接着做，请在刷新或关闭前点「导出报告」，选择「保存底稿」。下载的文件含原表数据。</p>');
  byId('dialog-content').append(byId('licenses').content.cloneNode(true));
});
// Only the hosted index has a sibling archive. Opening the self-contained
// file never exposes a broken link or serialises an operator's current data.
byId('offline').hidden = !/^https?:$/.test(location.protocol) ||
  !/\/(index\.html)?$/.test(location.pathname);
function route() {
  const key = location.hash.slice(1);
  if (modal.open) modal.close();
  choose(pages.has(key) ? key : 'conversion');
}
window.addEventListener('hashchange',route);
window.addEventListener('beforeprint',()=>pages.get(current).preparePrint?.());
window.addEventListener('afterprint',()=>byId('print-audit').replaceChildren());
route();
