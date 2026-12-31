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
  return `<div class="errorState" role="alert">${icon('alert',30)}<h2>请核对输入</h2><p>${esc(message)}</p></div>`;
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
    <div class="product">${scene(pack)}<small>${active?'包装示意':'参照原单'}</small></div>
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
