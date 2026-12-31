// Sheets stay in memory. The only persistent state is an explicit local download.
const sheetRoles = {
  orders: ['订单表','每种商品写一行。保留箱数还是件数，按客户确认的要求填。'],
  staged: ['待发表','填实际点到的数量。箱内的盒和盒里的件都不用再填。'],
  events: ['出库日志','按时间顺序填。冲销只写 void 和原单号，其他格子留空。'],
  catalog: ['规格表','同一商品的新旧包装分行写，每个版本只写一次。'],
  book: ['账面表','填盘点时账上的数量。同一库位的新旧包装分行记。'],
  counted: ['实盘表','只填点过的货。实物为零时，箱、盒、件都填 0。'],
};
const observedFields = [
  ['sku','商品编码'],['revision','实物版本'],['cases','整箱数'],
  ['boxes','箱外的盒数'],['pieces','散件数']
];
const orderFieldsHelp = [
  ['sku','商品编码'],['from','旧版本'],['to','新版本'],
  ['cases','原单箱数'],['old','原来每箱几件'],['inner','每盒件数'],['boxes','每箱盒数'],
  ['keep','cases 保留箱数，pieces 保留件数'],
  ['policy','whole 只收整箱，loose 允许拆包']
];
const fieldGuide = {
  orders:orderFieldsHelp, staged:observedFields,
  events:[['action','send 发货，void 冲销'],['id','出库单号'],...observedFields],
  catalog:[['sku','商品编码'],['revision','包装版本'],['inner','每盒件数'],['boxes','每箱盒数']],
  book:[['location','库位'],['sku','商品编码'],['revision','账面版本'],...observedFields.slice(2)],
  counted:[['location','库位'],...observedFields]
};
function sheetHelp(view,key) {
  const note=view==='dispatch' && key==='orders'?'分批出库只填一行订单。请另开底稿核对其他商品。':sheetRoles[key][1];
  return `<p>${esc(note)}</p><dl>${fieldGuide[key].map(([field,label])=>
    `<div><dt>${field}</dt><dd>${label}</dd></div>`).join('')}</dl>`;
}
const definition = {
  review:{kind:'order', title:'装车复核', roles:['orders','staged'], folder:'orders'},
  dispatch:{kind:'dispatch',title:'分批出库',roles:['orders','events'],folder:'dispatch'},
  inventory:{kind:'inventory',title:'库存盘点',roles:['catalog','book','counted'],folder:'inventory'},
};
const deskData = new Map();
const normText = s => s.replace(/^\ufeff/,'').replace(/\r\n?/g,'\n');
const roleName = key => sheetRoles[key]?.[0] || '输入';
const fileLimit = 4 * 1024 * 1024;
const maxRows = 10000;
function sampleTables(view, variant='staged') {
  const def=definition[view];
  return Object.fromEntries(def.roles.map(role=>[role, fixtures[def.folder+'/'+(role==='staged'?variant:role)]]));
}
function headingOf(source) {
  return normText(source).split('\n').find(s=>s.length>0) || '';
}
function countTable(source) {
  let n=-1;
  for(const line of source.split('\n')) if(line.length) n++;
  return Math.max(n,0);
}
function validateSize(data) {
  for(const [role,text] of Object.entries(data)) {
    if(typeof text!=='string' || text.length>fileLimit || new TextEncoder().encode(text).length>fileLimit)
      throw Error(roleName(role)+'大于 4 MiB，请按订单或盘点区域拆分。');
    if(countTable(text)>maxRows) throw Error(roleName(role)+'超过 10,000 行。请按订单或盘点区域拆分，保留完整的出库日志。');
  }
}
function auditRaw(view,data,format='json') {
  const def=definition[view];
  const [a,b,c='']=def.roles.map(key=>data[key]);
  return core.audit(def.kind,a,b,c,format);
}
function evaluateDesk(view,data) {
  validateSize(data);
  return JSON.parse(auditRaw(view,data));
}
function getDesk(view) {
  if(!deskData.has(view)) {
    const data=sampleTables(view);
    const report=evaluateDesk(view,data);
    if(report.errors) throw Error('Invalid embedded example');
    deskData.set(view,{data,report,origin:'示例数据',sample:true,prior:null});
  }
  return deskData.get(view);
}
function installDesk(view,data,report,origin,sample=false,notice='已按新表格更新报告。',compare=false) {
  if(report.errors) throw Error('Cannot apply invalid sheets');
  const {data:old,report:previous,origin:name,sample:wasSample}=getDesk(view);
  const reading=compare?compareReadings(view,old,data):null;
  const recount=reading?JSON.parse(reading):null;
  if(recount?.errors) throw Error(recount.errors[0].message);
  deskData.set(view,{data:{...data},report,origin,sample,recount,
    prior:{data:old,report:previous,origin:name,sample:wasSample}});
  if(modal.open) modal.close();
  choose(view);
  tell(notice);
}
function undoDesk(view) {
  const prior=getDesk(view).prior;
  if(!prior) return;
  deskData.set(view,{...prior,prior:null});
  choose(view);
  tell('已恢复上一份底稿。');
}
function restoreSource(view,text) {
  let file;
  try { file=JSON.parse(text); } catch { throw Error('读不出这份 JSON 文件。请选「保存底稿」时下载的文件。'); }
  const def=definition[view];
  if(file?.format!=='PackLedger/1' || file.workflow!==def.kind || !file.sheets ||
     typeof file.sheets!=='object' || Array.isArray(file.sheets) ||
     Object.keys(file.sheets).length!==def.roles.length ||
     !def.roles.every(k=>Object.hasOwn(file.sheets,k) && typeof file.sheets[k]==='string'))
    throw Error('请在原来的页面打开同类型的底稿。报告 JSON 只含结果，无法还原表格。');
  const tables=Object.fromEntries(def.roles.map(role=>[role,normText(file.sheets[role])]));
  validateSize(tables);
  return tables;
}
function workbook(view) {
  return JSON.stringify({format:'PackLedger/1', workflow:definition[view].kind, sheets:getDesk(view).data},null,2);
}
function deskExport(view) {
  const desk=getDesk(view), name='PackLedger-'+definition[view].title;
  showDialog('导出与保存',`<p>报告包含本轮所有记录，也包括筛掉的行。${desk.recount?'要保留两轮的变化，请单独导出对比表。':''}</p>
    ${desk.recount?'<button id="seeExportRepeat" class="quiet blue">查看并导出复点对比</button>':''}
    <div class="options">
    <button id="saveCsv"><span><b>报告 CSV</b><small>在表格里看结果和原表行号</small></span>${icon('save')}</button>
    <button id="saveJson"><span><b>报告 JSON</b><small>供程序读取，保留原始编码</small></span>${icon('save')}</button>
    <button id="saveDraft"><span><b>保存底稿</b><small>保留本轮原表，下次从「导入表格」继续</small></span>${icon('save')}</button>
    </div><p class="help">底稿没有加密，转发前请检查原表内容。</p>`);
  if(desk.recount) bind('seeExportRepeat',()=>showRecount(view));
  const save=(file,content,type)=>previewFile(file,content,type,()=>deskExport(view));
  bind('saveCsv',()=>save(name+'.csv',auditRaw(view,desk.data,'csv'),'text/csv'));
  bind('saveJson',()=>save(name+'.json',JSON.stringify(desk.report,null,2),'application/json'));
  bind('saveDraft',()=>save(name+'-底稿.json',workbook(view),'application/json'));
}
function pageActions(view) {
  byId('actions').innerHTML=`<button id="importSheets" class="button">${icon('upload',16)}导入表格</button>`;
  bind('importSheets',()=>openSheets(view,{fresh:true}));
}
function sourceBar(view) {
  const {data,origin,prior}=getDesk(view);
  const def=definition[view];
  return `<div class="sourceBar"><span class="sourceLabel">${icon('file',16)}${esc(origin)}</span>
    <div class="sources">${def.roles.map(key=>`<button data-source="${key}" title="查看和编辑${roleName(key)}">${roleName(key)} <b>${fmt(countTable(data[key]))}</b>${icon('edit',13)}</button>`).join('')}</div>
    <div class="sourceOps">${prior?`<button class="quiet" id="undoDesk">${icon('undo',15)}撤回更改</button>`:''}
    ${view==='dispatch'?'':`<button class="quiet blue" id="beginRepeat">${icon('list',15)}录入复点</button>`}
    <button class="quiet blue" id="deskSample">${icon('docs',15)}载入样单</button></div></div>`;
}
function bindSourceBar(view) {
  work.querySelectorAll('[data-source]').forEach(el=>el.onclick=()=>openSheets(view,{role:el.dataset.source}));
  if(byId('undoDesk')) bind('undoDesk',()=>undoDesk(view));
  if(byId('beginRepeat')) bind('beginRepeat',()=>{
    openSheets(view,{role:view==='review'?'staged':'counted',repeat:true});
  });
  if(byId('seeRepeat')) bind('seeRepeat',()=>showRecount(view));
  bind('deskSample',()=>{
    const variants=view==='review'?[
      ['首轮备货','两张表都是 714 件，装车前有三处要查','staged'],
      ['复点后清单','橙汁补一箱，苏打减一箱，乌龙茶改成整箱','verified'],
      ['异常清单','柚茶版本不对，苏打写了两遍，漏了橙汁，多了白桃','exceptions']
    ]:view==='inventory'?[['新旧箱规并存','北仓旧装橙汁少两件，南仓新装多两件']]:
      [['部分发货后冲销','第一批重传了一次，第二批已冲销，还欠 13 箱']];
    showDialog('载入样单',`<p>下面都是虚构数据。选中后会换掉当前底稿，可以撤回一次。</p>
      <div class="options">${variants.map(([name,note],i)=>`<button data-load="${i}"><span><b>${name}</b><small>${note}</small></span>${icon('right')}</button>`).join('')}</div>`);
    modal.querySelectorAll('[data-load]').forEach(el=>el.onclick=()=>{
      const [name,,variant]=variants[Number(el.dataset.load)];
      const data=sampleTables(view,variant);
      installDesk(view,data,evaluateDesk(view,data),'样单 · '+name,true,'已载入「'+name+'」。',getDesk(view).sample && view==='review');
    });
  });
}
