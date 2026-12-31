// Sheets stay in memory. The only persistent state is an explicit local download.
const sheetRoles = {
  orders: ['订单表','sku 填商品编码，from 和 to 填原、新包装版本，cases 填原箱数，old 填原每箱件数。inner 填新每盒件数，boxes 填新每箱盒数。keep 填 cases 保留箱数或 pieces 保留件数，policy 填 whole 只收整箱或 loose 允许拆包。'],
  staged: ['待发表','按实际版本登记已备货品。cases 是整箱数，boxes 是整箱以外的盒数，pieces 是其余散件。每个商品一行。'],
  events: ['出库日志','发货写 send 和新单号，再填商品、版本、箱、盒、件。冲销写 void 和原单号，后五列留空。记录按原顺序回放。'],
  catalog: ['规格表','每个商品和版本一行。inner 填每盒件数，boxes 填每箱盒数。新旧版本可并存。'],
  book: ['账面表','在同一盘点时点，按库位、商品和版本逐项登记整箱、独立内盒和剩余散件。'],
  counted: ['实盘表','未盘点的库位不要填行。确认库存为零时，把整箱、独立内盒和散件都填 0。'],
};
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
      throw Error(roleName(role)+'超过 4 MiB，请拆分后再试。');
    if(countTable(text)>maxRows) throw Error(roleName(role)+'超过 10,000 行，请按完整订单或盘点区域分批复核。');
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
    deskData.set(view,{data,report,origin:'合成样单',sample:true,prior:null});
  }
  return deskData.get(view);
}
function installDesk(view,data,report,origin,sample=false,notice='已按新表格重新核对',compare=false) {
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
  tell('已恢复上一次核对的底稿。');
}
function restoreSource(view,text) {
  let file;
  try { file=JSON.parse(text); } catch { throw Error('不是有效的 JSON 底稿。'); }
  const def=definition[view];
  if(file?.format!=='PackLedger/1' || file.workflow!==def.kind || !file.sheets ||
     typeof file.sheets!=='object' || Array.isArray(file.sheets) ||
     Object.keys(file.sheets).length!==def.roles.length ||
     !def.roles.every(k=>Object.hasOwn(file.sheets,k) && typeof file.sheets[k]==='string'))
    throw Error('请在对应页面载入同类型的 PackLedger 底稿。报告 JSON 不能作为底稿。');
  const tables=Object.fromEntries(def.roles.map(role=>[role,normText(file.sheets[role])]));
  validateSize(tables);
  return tables;
}
function workbook(view) {
  return JSON.stringify({format:'PackLedger/1', workflow:definition[view].kind, sheets:getDesk(view).data},null,2);
}
function deskExport(view) {
  const desk=getDesk(view), name='PackLedger-'+definition[view].title;
  showDialog('导出与保存',`<p>包含本轮全部记录。筛选只影响当前视图。${desk.recount?'上轮对比请单独导出，底稿只保留本轮输入。':''}</p>
    ${desk.recount?'<button id="seeExportRepeat" class="quiet blue">查看复点对比与导出</button>':''}
    <div class="options">
    <button id="saveCsv"><span><b>报告 CSV</b><small>用表格软件查看差异、处理意见和来源行</small></span>${icon('save')}</button>
    <button id="saveJson"><span><b>报告 JSON</b><small>保留原始编码和结构化结果，供程序读取</small></span>${icon('save')}</button>
    <button id="saveDraft"><span><b>保存底稿</b><small>保留输入表格，下次从「导入表格」继续核对</small></span>${icon('save')}</button>
    </div><p class="help">下载的底稿含原始数据，请自行妥善保管。</p>`);
  if(desk.recount) bind('seeExportRepeat',()=>showRecount(view));
  const save=(file,content,type)=>{saveFile(file,content,type+';charset=utf-8');modal.close();};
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
      ['首轮备货','总件数相同，仍有三项要复核','staged'],
      ['复点后清单','同一订单，逐项核对修正后的实物记录','verified'],
      ['异常清单','识别版本不符、重复行、漏项和单外商品','exceptions']
    ]:view==='inventory'?[['新旧箱规并存','三座仓库，核对盘盈、盘亏、账外和未盘记录']]:
      [['部分发货后冲销','重复上传首单，再冲销第二批，核对有效已发量']];
    showDialog('载入合成样单',`<p>替换当前底稿，可撤回一次。重要记录请先保存底稿。</p>
      <div class="options">${variants.map(([name,note],i)=>`<button data-load="${i}"><span><b>${name}</b><small>${note}</small></span>${icon('right')}</button>`).join('')}</div>`);
    modal.querySelectorAll('[data-load]').forEach(el=>el.onclick=()=>{
      const [name,,variant]=variants[Number(el.dataset.load)];
      const data=sampleTables(view,variant);
      installDesk(view,data,evaluateDesk(view,data),'样单 · '+name,true,'已载入合成样单。',getDesk(view).sample && view==='review');
    });
  });
}
