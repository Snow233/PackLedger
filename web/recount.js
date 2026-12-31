// A comparison is only meaningful if the order or the stock book is unchanged.
// Fresh imports, trial handoffs and unrelated samples start independent reviews.
const followState = {
  resolved:['ok','已解决'], introduced:['stop','新增差异'],
  pending:['warn','仍待复核'], removed:['warn','本轮未列'],
};
function compareReadings(view,old,data,format='json') {
  if(view==='review' && old.orders===data.orders) {
    return core.recheck('order',data.orders,'',old.staged,data.staged,format);
  }
  if(view==='inventory' && old.catalog===data.catalog && old.book===data.book) {
    return core.recheck('inventory',data.catalog,data.book,old.counted,data.counted,format);
  }
  return null;
}
function recountNote(report) {
  const totals=['已解决 '+fmt(report.resolved)+' 项','新增 '+fmt(report.introduced)+' 项','仍待复核 '+fmt(report.pending)+' 项'];
  if(report.removed) totals.push('本轮未列 '+fmt(report.removed)+' 项');
  return totals.join('　');
}
function recountBar(r) {
  if (!r) return '';
  return `<button class="recountBar ${r.removed?'checkRemoved':''}" id="seeRepeat">
    <b>${icon('list',16)}复点对比</b><span>${esc(recountNote(r))}</span>
    <span class="blue">查看变化 ${icon('right',15)}</span></button>`;
}
function reading(side,label) {
  if(!side) return `<div><span>${label}</span>未列出</div>`;
  const quantity=Number.isInteger(side.actual)?fmt(side.actual)+' 件':'';
  const version=side.observed_revision && side.observed_revision!==side.revision?'实物 '+side.observed_revision:'';
  const amounts=[version,quantity,side.observed].filter(Boolean).join(' · ');
  return `<div><span>${label}</span><b>${esc(side.title)}</b>
    ${amounts?`<small>${esc(amounts)}</small>`:''}</div>`;
}
function recountLine(row) {
  const item=row.current??row.previous;
  const desc=[item.location,item.revision].filter(Boolean).join(' · ');
  return `<article class="readingLine">
    <div class="readingKey"><b>${esc(item.sku)}</b><small>${esc(desc)}</small></div>
    ${reading(row.previous,'上轮')}${reading(row.current,'本轮')}
    <div>${badge(...followState[row.state])}</div>
  </article>`;
}
function showRecount(view) {
  const {recount:r,prior,data}=getDesk(view);
  if(!r) return;
  const same=view==='inventory'?'规格表与账面表相同，按库位、商品和版本对比。':'订单表相同，按商品对比。';
  const hint=r.removed?'本轮未列出的记录仍需核实去向。':'两轮均相符的项目已省略。';
  showDialog('复点对比',`<div class="recountDialog">
    <div id="repeatTop"><h3>待复核　${fmt(r.previous_blocked)} 项 → ${fmt(r.current_blocked)} 项</h3>
      <button id="repeatCsv" class="button small">${icon('save',15)}导出对比表</button></div>
    <p class="help">${same}${hint}</p>
    <div class="readingSummary">${esc(recountNote(r))}</div>
    <div id="repeatLines"></div><div class="paging" id="repeatPager"></div>
    </div>`,true);
  bind('repeatCsv',()=>{
    const csv=compareReadings(view,prior.data,data,'csv');
    previewFile('PackLedger-'+definition[view].title+'-复点对比.csv',csv,'text/csv',()=>showRecount(view));
  });
  const size=6;
  let page=0;
  function update() {
    const start=page*size, shown=r.rows.slice(start,start+size);
    byId('repeatLines').innerHTML=shown.length?shown.map(recountLine).join(''):
      '<div class="emptyTable">两轮均未发现差异。</div>';
    const control=byId('repeatPager');
    control.innerHTML=pager(start,shown.length,r.rows.length,'项',size,'repeat');
    for(const [action,change] of [['Back',-1],['Next',1]]) {
      const button=byId('repeat'+action);
      if(button) button.onclick=()=>{
        page+=change;
        update();
        modal.scrollTop=0;
        byId('repeat'+action)?.focus({preventScroll:true});
      };
    }
  }
  update();
}
