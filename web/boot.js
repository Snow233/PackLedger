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
  showDialog('关于 PackLedger', '<p>本工作台使用 MoonBit 编译的计算模块，示例为合成数据。当前页面的输入关闭后即丢失，导出的文件请自行保管。出库数量和包装版本仍需人工核实。</p>');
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
