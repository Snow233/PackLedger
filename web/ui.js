const byId = id => document.getElementById(id);
const work = byId('work');
const modal = byId('modal');
const fmt = n => n.toLocaleString('zh-CN');
const signed = n => (n > 0 ? '+' : n < 0 ? '−' : '') + fmt(Math.abs(n));
const esc = value => String(value).replace(/[&<>"']/g, ch => ({
  '&':'&amp;', '<':'&lt;', '>':'&gt;', '"':'&quot;', "'":'&#39;'
})[ch]);
const pages = new Map();
let current;
let toastTimer;
function tell(message) {
  const toast = byId('toast');
  toast.textContent = message;
  toast.hidden = false;
  clearTimeout(toastTimer);
  toastTimer = setTimeout(() => { toast.hidden = true; }, 3000);
}
function showDialog(title, html, wide = false) {
  byId('dialog-title').textContent = title;
  byId('dialog-content').innerHTML = html;
  modal.classList.toggle('wide',wide);
  if (!modal.open) modal.showModal();
  modal.scrollTop=0;
}
function bind(id, fn) { byId(id).addEventListener('click', fn); }
function saveFile(name, content, type = 'text/plain;charset=utf-8') {
  const value = URL.createObjectURL(new Blob([content], {type}));
  const a = document.createElement('a');
  a.href = value;
  a.download = name;
  document.body.append(a);
  a.click();
  a.remove();
  setTimeout(()=>URL.revokeObjectURL(value), 30000);
}
function csvCell(value) {
  const raw = String(value ?? '');
  // Avoid interpreting identifiers as formulas when opened in spreadsheets.
  const safe = typeof value === 'string' && /^[\s\u0000-\u001f]*[=+@＝＋＠\-－]/u.test(raw) ? "'" + raw : raw;
  return '"' + safe.replaceAll('"','""') + '"';
}
function csv(rows) { return '\ufeff' + rows.map(row=>row.map(csvCell).join(',')).join('\r\n') + '\r\n'; }
function validate(ok) {
  byId('print').disabled = !ok;
  byId('export').disabled = !ok;
}
function labelNumber(id, name, value, unit, min = 0) {
  return `<label class="field"><span>${name}</span>
    <span class="entry"><input id="${id}" type="text" inputmode="numeric" autocomplete="off" data-min="${min}" aria-label="${name}" value="${esc(value)}" maxlength="32" spellcheck="false">
    <span>${unit}</span></span></label>`;
}
function values(ids) { return ids.map(id => byId(id).value); }
function checkFields(root) {
  for (const input of root.querySelectorAll('[data-min]')) {
    const n = input.value;
    const bad = !input.disabled && (!/^\d+$/.test(n) || Number(n) > 2147483647 || Number(n) < Number(input.dataset.min));
    input.setAttribute('aria-invalid', String(bad));
  }
}
function badge(state, text) {
  const symbol = {ok:'good', warn:'alert', stop:'alert', muted:'info', info:'info'}[state];
  return `<span class="badge ${state}">${icon(symbol,15)}${esc(text)}</span>`;
}
function problemPanel(message) {
  return `<div class="errorState" role="alert">${icon('alert',30)}<h2>暂时算不出结果</h2><p>${esc(message)}</p></div>`;
}
function resetButton(title) {
  return `<button id="reset" class="quiet" title="${esc(title)}">${icon('reset',15)}重置</button>`;
}
function quantityStrip(pack) {
  return `<div class="quantities">${[['cases','箱'],['boxes','盒'],['pieces','件']].map(([key,unit]) =>
    `<span class="${key} ${pack[key]===0?'empty':''}"><b>${fmt(pack[key])}</b> ${unit}</span>`).join('')}</div>`;
}
function plate({label, total, pack, note, status, blocked = false, blank = false}) {
  const active = !blank && total !== undefined;
  return `<div class="plate ${blocked?'blocked':''}">
    <div class="blueprint"></div>
    <div class="readout" aria-live="polite">
      <div class="eyebrow">${esc(label)}</div>
      <div class="heroAmount ${active && total>999999?'long':''}">${active?fmt(total)+' <small>件</small>':'待确认'}</div>
      ${active?quantityStrip(pack):''}
      <div class="heroNote">${esc(note)}</div>
      <div>${status}</div>
    </div>
    <div class="product">${scene(pack)}<small>${active?'分装示意':'按原件数示意'}</small></div>
  </div>`;
}
function choose(page) {
  if (!pages.has(page)) return;
  current = page;
  if (location.hash !== '#'+page && /^https?:$/.test(location.protocol)) {
    history.replaceState(null,'','#'+page);
  }
  document.body.dataset.page = current;
  const p = pages.get(page);
  byId('title').textContent = p.title;
  byId('subtitle').textContent = p.subtitle;
  document.title = 'PackLedger · ' + p.title;
  byId('actions').replaceChildren();
  byId('views').querySelectorAll('[data-section]').forEach(b=>{
    if (b.dataset.section === current) b.setAttribute('aria-current','page');
    else b.removeAttribute('aria-current');
  });
  validate(true);
  p.mount();
  byId('views').querySelector('[aria-current]')?.scrollIntoView({block:'nearest',inline:'nearest'});
  window.scrollTo(0,0);
}

// Some embedded browsers do not provide a download manager. Let the operator
// read or copy the exact report without granting the page clipboard read access.
function previewFile(name,content,type,back=null) {
  const text=content.replace(/^\ufeff/,'');
  const shortened=text.length>1_000_000;
  const tabular=type==='text/csv';
  showDialog('导出预览',`<section class="filePreview">
    <div class="previewTitle"><b>${esc(name)}</b><span class="help">UTF-8 · ${fmt(new TextEncoder().encode(content).length)} 字节</span></div>
    <textarea id="outputText" aria-label="导出内容" readonly wrap="off" spellcheck="false"></textarea>
    <p class="help" id="previewHelp" role="status">${shortened?'这里只显示开头一段。复制和下载都包含全文。':''}${tabular?'下载的 CSV 带 UTF-8 标记，复制时只取正文。':'文件中有原始记录，转发前请检查内容。'}</p>
    <div class="previewActions">${back?`<button id="previewBack" class="quiet">${icon('prev',15)}返回</button>`:''}
      <div class="links"><button id="copyOutput" class="button small">复制全文</button>
      <button id="downloadOutput" class="button small primary">${icon('save',15)}下载文件</button></div>
    </div></section>`,true);
  const box=byId('outputText'), help=byId('previewHelp');
  box.value=shortened?text.slice(0,5000)+'\n…':text;
  if(back) bind('previewBack',back);
  bind('downloadOutput',()=>{
    saveFile(name,content,type+';charset=utf-8');
    help.textContent='已交给浏览器下载。没找到文件时，可以点「复制全文」。';
  });
  bind('copyOutput',async()=>{
    try {
      await navigator.clipboard.writeText(text);
      help.textContent='全文已复制。';
    } catch {
      box.value=text;
      box.focus();
      box.select();
      help.textContent='全文已选中。请按复制快捷键，或长按后选「复制」。';
    }
  });
}
