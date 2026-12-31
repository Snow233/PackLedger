const pageSize = 12;
const typeTone=code=>code==='ok'?'ok':code==='extra'||code==='short'||code==='packaging'||code==='split'?'warn':'stop';
const showCount=n=>Number.isInteger(n)?fmt(n):'—';
function difference(delta) {
  if(!Number.isInteger(delta)) return '<span class="quietNum">—</span>';
  return `<span class="difference ${delta===0?'neutral':delta>0?'plus':'minus'}">${signed(delta)}</span>`;
}
// An absent or ambiguous quantity must not turn into a zero in the headline.
function reviewNote(inventory,r) {
  const comparable=r.rows.every(row=>Number.isInteger(row.expected) && Number.isInteger(row.actual));
  const totals=comparable?r.rows.reduce((s,row)=>[s[0]+row.expected,s[1]+row.actual],[0,0]):null;
  const unit=inventory?'项':'种';
  if(r.clear) {
    return inventory?'各库位实盘件数都和账面一致。':
      '共 '+fmt(totals[0])+' 件，包装版本和装法也都对得上。';
  }
  const counts=new Map();
  for(const row of r.rows) {
    if(row.code!=='ok') counts.set(row.title,(counts.get(row.title)||0)+1);
  }
  const summary=[...counts].slice(0,4).map(([label,n])=>label+' '+fmt(n)+' '+unit);
  const prefix=totals && totals[0]===totals[1]?'两张表都是 '+fmt(totals[0])+' 件。':'';
  if(counts.size>4) summary.push('其余问题见明细');
  return (prefix?prefix+'\n':'')+summary.join('，')+'。';
}
function renderNote(note) {
  return esc(note).replace(/(?:[^，。\s]+\s+)?\d[\d,]* (?:种|项|件)/g,part=>'<span>'+part+'</span>');
}
function reviewBanner(view,r,repeat=null) {
  const inventory=view==='inventory';
  const count=r.rows.length;
  const share=count?(r.matched/count*100).toFixed(2):0;
  let title=r.clear?(inventory?'账实相符':'备货与订单相符'):`${fmt(r.blocked)} 项待复核`;
  let note=reviewNote(inventory,r);
  if(repeat?.removed) {
    if(r.clear) title=fmt(repeat.removed)+' 项去向待查';
    note=(r.clear?'本轮都相符。':'')+'上轮有 '+fmt(repeat.removed)+' 项这次没列出，点「查看变化」找原记录。';
  }
  const clear=r.clear && !repeat?.removed;
  return `<section class="auditHero ${clear?'cleared':''}" aria-label="核对概览">
    <div class="heroMain"><div class="auditLead">${icon(clear?'good':'alert',24)}<h2>${title}</h2></div>
      <p>${renderNote(note)}</p></div>
    <div class="heroStats"><div><span>${inventory?'盘点明细':'商品种类'}</span><strong>${fmt(count)}</strong></div>
      <div><span>本轮相符</span><strong>${fmt(r.matched)}</strong></div><div><span>本轮待查</span><strong>${fmt(r.blocked)}</strong></div>
      <div class="share" role="img" aria-label="相符 ${r.matched} 项，待复核 ${r.blocked} 项">
        <i style="width:${share}%"></i></div>
    </div>${deskScene(inventory)}</section>`;
}
function rowHead(inventory) {
  return `<thead><tr><th>商品 / 版本</th>${inventory?'<th>库位</th>':''}
    <th class="num">${inventory?'账面':'应发'}件数</th><th class="num">${inventory?'实盘':'已备'}件数</th>
    <th class="num">差额</th><th>${inventory?'实盘':'实际'}包装</th><th>核对结果</th><th>操作</th></tr></thead>`;
}
function checkLine(view,row,index,print=false) {
  const stock=view==='inventory';
  const name=esc(row.sku),rev=esc(row.revision);
  const versions=stock?[rev]:[rev?'目标 '+rev:''];
  if(!stock && row.observed_revision && row.observed_revision!==row.revision) {
    versions.push('实物 '+esc(row.observed_revision));
  }
  const id=`<span class="itemName"><b>${name}</b><small>${versions.filter(Boolean).join(' · ')||'版本不明'}</small></span>`;
  return `<tr class="reviewLine"><td class="identity">${id}</td>
    ${stock?`<td class="place">${esc(row.location)}</td>`:''}
    <td class="num planNum" data-field="${stock?'账面':'应发'}">${showCount(row.expected)}</td>
    <td class="num realNum" data-field="${stock?'实盘':'已备'}">${showCount(row.actual)}</td>
    <td class="num gapNum" data-field="差额">${difference(row.delta)}</td>
    <td class="actualPack">${esc(row.observed||'—')}</td>
    <td class="verdict">${badge(typeTone(row.code),row.title)}</td>
    <td class="more">${print?esc(row.detail):`<button class="quiet blue" data-row="${index}" aria-label="${name}${stock?' '+rev+' '+esc(row.location):''} 明细">明细${icon('right',14)}</button>`}</td></tr>`;
}
function facts(rows) {
  return `<dl class="facts">${rows.map(([k,v])=>`<div><dt>${esc(k)}</dt><dd>${esc(v)}</dd></div>`).join('')}</dl>`;
}
function showRow(view,index) {
  const r=getDesk(view).report.rows[index], stock=view==='inventory';
  const info=[];
  if(stock) info.push(['库位',r.location]);
  info.push([stock?'包装版本':'目标版本',r.revision||(r.code==='unexpected'?'无对应订单':'待核实')]);
  if(!stock) info.push(['实物版本',r.observed_revision||(r.code==='missing'?'缺待发记录':'版本不明')]);
  if(!stock && Number.isInteger(r.before)) info.push(['原单数量',fmt(r.before)+' 件']);
  function quantity(value,pack) {
    if(!Number.isInteger(value)) return pack?pack+'（无法换算）':'暂无记录';
    return fmt(value)+' 件'+(pack?'　·　'+pack:'');
  }
  info.push([stock?'账面数量':'应发数量',quantity(r.expected,r.proposed)],
    [stock?'实盘数量':'已备数量',quantity(r.actual,r.observed)]);
  if(Number.isInteger(r.delta)) info.push([stock?'实盘减账面':'已备减应发',signed(r.delta)+' 件']);
  showDialog(r.sku+' · 复核明细',`<div class="detailCallout">${badge(typeTone(r.code),r.title)}<p>${esc(r.detail)}</p></div>
    ${facts(info)}<h3 class="minorTitle">查看原表</h3>
    <div class="rowLinks">${r.refs.map((ref,i)=>`<button class="button small" data-ref="${i}">${icon('locate',15)}${roleName(ref.source)} · 第 ${ref.line} 行</button>`).join('')}
    ${r.code==='missing'||r.code==='uncounted'||r.code==='no_spec'||r.code==='unexpected'?
      `<button class="button small" id="missingSource">${icon('edit',14)}编辑${r.code==='missing'?'待发表':r.code==='uncounted'?'实盘表':r.code==='no_spec'?'规格表':stock?'账面表':'订单表'}</button>`:''}
    </div><p class="help">${stock?'点行号可以查看和修改这次盘点的记录。':'点行号打开原表。关闭编辑框可放弃修改。'}</p>`);
  modal.querySelectorAll('[data-ref]').forEach(el=>el.onclick=()=>{
    const ref=r.refs[Number(el.dataset.ref)];
    openSheets(view,{role:ref.source,line:ref.line});
  });
  if(byId('missingSource')) bind('missingSource',()=>{
    const role=r.code==='missing'?'staged':r.code==='uncounted'?'counted':r.code==='no_spec'?'catalog':stock?'book':'orders';
    openSheets(view,{role});
  });
}
function pager(start,count,total,unit='项',limit=pageSize,prefix='page') {
  const end=start+count;
  return `<span role="status">${count?fmt(start+1)+'–'+fmt(end)+' / ':''}${fmt(total)} ${unit}</span>
    ${total>limit?`<div class="links"><button class="iconBtn" aria-label="上一页" id="${prefix}Back" ${start===0?'disabled':''}>${icon('prev',16)}</button><button class="iconBtn" aria-label="下一页" id="${prefix}Next" ${end===total?'disabled':''}>${icon('right',16)}</button></div>`:''}`;
}
function bindPager(update) {
  if(!byId('pageBack')) return;
  for(const [id,change] of [['pageBack',-1],['pageNext',1]]) bind(id,()=>{
    update(change);
    const button=byId(id);
    if(button && !button.disabled) button.focus({preventScroll:true});
    byId('tableTop').scrollIntoView({block:'nearest'});
  });
}
function showReview(view) {
  const stock=view==='inventory', {report,recount}=getDesk(view);
  work.innerHTML=`<div class="desk">${reviewBanner(view,report,recount)}
    <section class="panel auditPanel">${sourceBar(view)}${recountBar(recount)}
    <div class="tableTools" id="tableTop">
      <div class="filters" role="group" aria-label="核对状态">${[['all','全部',report.rows.length],['issues','待复核',report.blocked],['ok','相符',report.matched]].map(([k,label,n])=>`<button data-filter="${k}">${label} <b>${n}</b></button>`).join('')}</div>
      <label class="tableSearch">${icon('search',16)}<input id="search" type="search" aria-label="搜索核对结果" placeholder="${stock?'搜索商品、版本或库位':'搜索商品或版本'}" autocomplete="off"></label>
    </div>
    <div id="checkTable"></div>
    <div class="tableFoot"><span class="help">${icon('info',15)} 差额 = ${stock?'实盘 − 账面':'已备 − 应发'}　「—」表示数量无法核实</span><div class="paging" id="paging"></div></div>
    </section></div>`;
  pageActions(view);
  bindSourceBar(view);
  let state='all', page=0;
  const filters=[...work.querySelectorAll('[data-filter]')];
  function update() {
    const q=byId('search').value.trim().toLowerCase();
    const positions=[];
    report.rows.forEach((r,i)=>{
      if((state==='issues' && r.code==='ok')||(state==='ok' && r.code!=='ok')) return;
      if(q && ![r.sku,r.revision,r.observed_revision,r.location,r.title].some(x=>x.toLowerCase().includes(q))) return;
      positions.push(i);
    });
    const start=page*pageSize;
    const list=positions.slice(start,start+pageSize);
    filters.forEach(el=>el.setAttribute('aria-pressed',String(state===el.dataset.filter)));
    byId('checkTable').innerHTML=list.length?`<table class="checkGrid ${stock?'stockGrid':''}" aria-label="${stock?'盘点明细':'备货核对明细'}">
      ${rowHead(stock)}<tbody>${list.map(i=>checkLine(view,report.rows[i],i)).join('')}</tbody></table>`:
      `<div class="emptyTable">${icon('search',24)}<b>没找到符合条件的记录</b><button class="quiet blue" id="clearFilter">显示全部</button></div>`;
    byId('paging').innerHTML=pager(start,list.length,positions.length);
    work.querySelectorAll('[data-row]').forEach(el=>el.onclick=()=>showRow(view,Number(el.dataset.row)));
    if(byId('clearFilter')) bind('clearFilter',()=>{byId('search').value='';state='all';page=0;update()});
    bindPager(n=>{page+=n;update()});
  }
  filters.forEach(el=>el.onclick=()=>{state=el.dataset.filter;page=0;update()});
  byId('search').oninput=()=>{page=0;update()};
  update();
}
function registerReview(view,iconName,subtitle) {
  pages.set(view,{title:definition[view].title,icon:iconName,subtitle,
    mount:()=>showReview(view),
    exportMenu:()=>deskExport(view),
    preparePrint(){
      const {report:r,recount}=getDesk(view);
      byId('print-audit').innerHTML=`<p>${esc(getDesk(view).origin)}　本轮共 ${r.rows.length} 项，${r.blocked} 项待复核</p>${recount?`<p>复点对比　${esc(recountNote(recount))}</p>`:''}
        <table class="paperGrid">${rowHead(view==='inventory').replace('操作','说明')}<tbody>
        ${r.rows.map((row,i)=>checkLine(view,row,i,true)).join('')}</tbody></table>`;
    }
  });
}
registerReview('review','ledger','点「明细」查包装和数量，再点行号看原始记录。');
registerReview('inventory','warehouse','分库位和包装版本核对。未盘点和实盘为零会分开列出。');

// The conversion form knows an intended order and a total count only.
// Neither is evidence of how the actual goods have been packed.
function plainCell(value) {
  return '"'+String(value).replaceAll('"','""')+'"';
}
function trialSheets(view, inputs, key, sku, from, to) {
  const [count,old,inner,boxes]=inputs;
  const keep=key==='cases'?'cases':'pieces';
  const policy=key==='loose'?'loose':'whole';
  const header=sampleTables(view);
  const target=view==='review'?'staged':'events';
  const order=[sku,from,to,count,old,inner,boxes,keep,policy].map(plainCell).join(',');
  return {orders:headingOf(header.orders)+'\n'+order+'\n',[target]:headingOf(header[target])+'\n'};
}
function trialToSheet(item) {
  showDialog('创建核对底稿',`
    <div class="detailCallout"><b>应发 ${fmt(item.after)} 件 · ${esc(item.packed)}</b><p>${conditions[trial.key].join(' · ')}。只带入订单，待发表或出库日志留空。</p></div>
    <div class="draftFields"><label class="field"><span>商品编码</span><input id="trialSku" autocomplete="off" value="A" maxlength="120"></label>
    <div class="pair"><label class="field"><span>原包装版本</span><input id="trialFrom" autocomplete="off" value="v1" maxlength="120"></label>
      <label class="field"><span>新包装版本</span><input id="trialTo" autocomplete="off" value="v2" maxlength="120"></label></div></div>
    <div id="trialIssue" role="alert"></div>
    <p class="help draftTip">先选要核对的表。点「核对并应用」后才会替换原底稿。</p>
    <div class="draftOps"><button id="goJournal" class="button">${icon('truck',16)}分批出库</button>
    <button id="goReview" class="button primary">${icon('ledger',16)}装车复核</button></div>`);
  function open(view) {
    const [sku,from,to]=values(['trialSku','trialFrom','trialTo']);
    const target=view==='review'?'staged':'events';
    const seed=trialSheets(view,trial.inputs,trial.key,sku,from,to);
    const check=evaluateDesk(view,seed);
    const issue=check.errors?.[0]?.message ?? check.rows?.find(r=>r.code!=='missing')?.detail;
    if(issue) { byId('trialIssue').innerHTML=`<p class="importError">${esc(issue)}</p>`; return; }
    openSheets(view,{seed,role:target,line:2});
  }
  bind('goReview',()=>open('review'));
  bind('goJournal',()=>open('dispatch'));
}
function offerTrial(item) {
  byId('handoff').innerHTML=`<button id="fromTrial" class="button small primary">创建底稿 ${icon('arrow',15)}</button>`;
  bind('fromTrial',()=>trialToSheet(item));
}
