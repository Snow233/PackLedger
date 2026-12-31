byId('brand').insertAdjacentHTML('afterbegin',brandSymbol);
for (const el of document.querySelectorAll('[data-icon]')) el.outerHTML = icon(el.dataset.icon,17);
for (const [key, p] of pages) {
  const button = document.createElement('button');
  button.dataset.section = key;
  button.innerHTML = icon(p.icon,18) + p.title;
  button.onclick = () => { if (key !== current) choose(key); };
  byId('views').append(button);
}
bind('print', () => window.print());
bind('export', () => {
  const page = pages.get(current);
  const rows = page.report();
  if (rows) saveFile('PackLedger-' + page.title + '.csv', csv(rows),'text/csv;charset=utf-8');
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
choose('conversion');
