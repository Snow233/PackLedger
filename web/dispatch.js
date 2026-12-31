// Append an event without rewriting earlier rows or changing the column order.
// The header was already validated by MoonBit. It consists only of known,
// ASCII field names and may be quoted, reordered, comma or tab separated.
function appendTicket(text,values) {
  const header=headingOf(text);
  const delimiter=header.includes('\t')?'\t':',';
  const fields=header.replaceAll('"','').split(delimiter);
  const record=fields.map(key=>plainCell(values[key]??'')).join(delimiter);
  return text+(text.endsWith('\n')?'':'\n')+record+'\n';
}
function ticketLabel(ticket) {
  return ticket.effect==='replay'?'重复忽略':ticket.effect==='reversed'?'已冲销':'已计入';
}
function ticketTone(ticket) {
  return ticket.effect==='replay'?'muted':ticket.effect==='reversed'?'warn':'ok';
}
function ticketName(ticket) { return ticket.action==='send'?'发货':'冲销'; }
function nextTicket(r) {
  const used=new Set([...r.active,...r.voided]);
  let n=1;
  while(used.has('OUT-'+String(n).padStart(2,'0'))) n++;
  return 'OUT-'+String(n).padStart(2,'0');
}
function recordDialog(undo=null) {
  const {report:r,data,sample}=getDesk('dispatch');
  const reversing=undo!==null;
  const info=`<b>${esc(r.sku)} · ${esc(r.revision)}</b>
    <p>${r.remaining?'尚欠 '+fmt(r.remaining)+' 件，建议分装为 '+esc(r.outstanding):r.excess?'已超发 '+fmt(r.excess)+' 件，请核实单号和实际记录。':'当前已按订单发足。'}</p>`;
  const editor=reversing?
    `<p>将在日志末尾添加冲销记录，撤销 <b>${esc(undo.id)}</b> 的 ${fmt(undo.delta)} 件。原始记录会保留。</p>`:
    `<div class="draftFields"><label class="field"><span>出库单号</span><input id="newTicket" autocomplete="off" value="${nextTicket(r)}" maxlength="120"></label>
      <div class="sendAmounts">${labelNumber('sendCases','整箱','0','箱')}${labelNumber('sendBoxes','独立内盒','0','盒')}${labelNumber('sendPieces','散件','0','件')}</div></div>`;
  showDialog(reversing?'整笔冲销':'登记一笔发货',`<div class="ticketEdit"><div class="detailCallout">${info}</div>${editor}
    <p class="help">${reversing?'更正发货请使用新单号。':'只登记实际发出的数量，已发整箱内的盒、件不再重复填。'}操作仅更新本地底稿。</p>
    <div id="sendError" role="alert"></div>
    <div class="draftOps"><button id="cancelAdd" class="button">取消</button>
      <button class="button primary" id="addEvent">${reversing?'确认冲销':'登记并核对'}</button></div></div>`);
  bind('cancelAdd',()=>modal.close());
  bind('addEvent',()=>{
    const target=byId('sendError');
    const reject=message=>{target.innerHTML=`<p class="importError">${icon('alert',16)}${esc(message)}</p>`;};
    let record={action:'void',id:undo?.id};
    if(!reversing) {
      const [id,cases,boxes,pieces]=values(['newTicket','sendCases','sendBoxes','sendPieces']);
      if([...r.active,...r.voided].includes(id)) return reject('这个单号已经登记过。新增发货请使用新单号。');
      if([cases,boxes,pieces].every(x=>/^0+$/.test(x))) return reject('请填写至少一种实际发出的包装数量。');
      record={action:'send',id,sku:r.sku,revision:r.revision,cases,boxes,pieces};
      checkFields(modal);
    }
    const proposed={...data,events:appendTicket(data.events,record)};
    try {
      const report=evaluateDesk('dispatch',proposed);
      if(report.errors) return reject(report.errors[0].message);
      installDesk('dispatch',proposed,report,sample?'已编辑样单':'本地日志',sample,reversing?'已增加一条冲销记录。':'已登记发货并更新余额。');
    } catch(e) {reject(e.message);}
  });
}
function flowGraph(r,start,end) {
  const max=r.steps.reduce((n,step)=>Math.max(n,step.sent),Math.max(1,r.expected));
  const before=start?r.steps[start-1].sent:0;
  const shown=r.steps.slice(start,end);
  const x=i=>24+(i/Math.max(1,shown.length))*454;
  const y=n=>128-(n/max)*97;
  const target=y(r.expected);
  let shape=`M24 ${y(before)}`, dots='';
  shown.forEach((s,i)=>{
    const px=x(i+1),py=y(s.sent);
    shape+=` H${px} V${py}`;
    const color=s.effect==='reversed'?'#be6200':s.effect==='replay'?'#71839d':'#245ad5';
    dots+=`<circle cx="${px}" cy="${py}" r="4.5" fill="${color}" stroke="white" stroke-width="1.8"><title>第 ${s.line} 行 · ${esc(s.id)} · 已发 ${fmt(s.sent)} 件</title></circle>`;
  });
  const endX=shown.length?478:24;
  const finalValue=shown.at(-1)?.sent??before;
  const allDeltas=shown.map(s=>fmt(s.sent)).join('、');
  return `<div class="chartTop"><b>有效已发走势</b><span>${start?'第 '+(start+1)+'–'+end+' 笔':'第 1–'+end+' 笔'} · 件</span></div>
    <svg viewBox="0 0 506 158" class="flowGraph" role="img" aria-label="${esc('本页逐笔有效已发件数 '+allDeltas)}">
      <defs><linearGradient id="flowShade" x1="0" x2="0" y1="0" y2="1"><stop stop-color="#6597f8" stop-opacity=".34"/><stop offset="1" stop-color="#6597f8" stop-opacity=".04"/></linearGradient></defs>
      <path d="M24 128H478M24 79H478M24 31H478" stroke="#dfe8f5" fill="none"/>
      <path d="M24 ${target}H478" stroke="#179078" stroke-width="1.6" stroke-dasharray="5 5"/>
      <text x="24" y="${target-8}" font-size="12" fill="#126e5c">应发 ${fmt(r.expected)}</text>
      <path d="${shape} V128 H24Z" fill="url(#flowShade)"/>
      <path d="${shape}" fill="none" stroke="#2f65db" stroke-width="2.5" stroke-linejoin="round"/>
      <circle cx="24" cy="${y(before)}" r="3.3" fill="#3161bd"/>${dots}
      <g font-size="12" fill="#54709c"><text x="24" y="148">期初 ${fmt(before)}</text><text x="${endX}" y="148" text-anchor="end">期末 ${fmt(finalValue)}</text></g>
    </svg>`;
}
function ticketHead(print=false) {
  return `<thead><tr><th>行</th><th>出库单号</th><th>事件</th><th>登记包装</th>
    <th class="num">计入件数</th><th class="num">有效已发</th><th>处理结果</th>${print?'':'<th>操作</th>'}</tr></thead>`;
}
function ticketLine(ticket,index,active,print=false) {
  const canVoid=ticket.effect==='shipped' && active.has(ticket.id);
  const action=canVoid?`<button data-void="${index}" class="quiet blue" aria-label="冲销 ${esc(ticket.id)}">冲销</button>`:
    `<button data-locate="${index}" class="quiet blue" aria-label="定位日志第 ${ticket.line} 行">定位</button>`;
  const title=ticket.effect==='shipped' && !canVoid?'已被冲销':ticketLabel(ticket);
  return `<tr>
    <td class="traceIndex">${ticket.line}</td>
    <td class="traceName"><b>${esc(ticket.id)}</b></td>
    <td class="traceAction">${ticketName(ticket)}</td>
    <td class="tracePack">${esc(ticket.packing||'整笔')}</td>
    <td class="num traceDelta">${difference(ticket.delta)}</td><td class="num traceSent">${fmt(ticket.sent)}</td>
    <td class="traceStatus">${badge(title==='已被冲销'?'muted':ticketTone(ticket),title)}</td>
    ${print?'':`<td class="traceOp">${action}</td>`}</tr>`;
}
function mountJournal() {
  const {report:r}=getDesk('dispatch'),active=new Set(r.active);
  const tone=r.excess?'stop':r.remaining?'warn':'ok';
  const verdict=r.excess?'超发 '+fmt(r.excess)+' 件':r.remaining?'尚欠 '+fmt(r.remaining)+' 件':'已按计划发足';
  const note=r.excess?'核对超出的出库记录，其他商品不能冲抵。':r.remaining?'剩余建议分装　'+r.outstanding:'已发件数等于应发件数。';
  const count=r.steps.length;
  work.innerHTML=`<div class="desk">
    <div class="flowBanner"><div class="dispatchSummary">
      <div class="journalHeader"><h2>${esc(r.sku)} <small>${esc(r.revision)}</small></h2>${badge(tone,verdict)}</div>
      <div class="flowStats"><span>有效已发 <strong>${fmt(r.sent)}</strong> 件</span><span>应发 <b>${fmt(r.expected)}</b> 件</span></div>
      <p>${esc(note)}</p>
      <div class="journalNumbers"><span>有效单号 <b>${fmt(r.active.length)}</b></span><span>已冲销 <b>${fmt(r.voided.length)}</b></span><span>忽略重试 <b>${fmt(r.replays)}</b></span></div>
    </div><div id="graph" class="chart"></div></div>
    <section class="panel auditPanel">${sourceBar('dispatch')}
      <div class="tableTools" id="tableTop"><h2>事件记录 <small>${fmt(count)} 笔</small></h2>
      <button id="newEvent" class="button small primary">${icon('add',16)}登记发货</button></div>
      <div id="journalRows"></div>
      <div class="tableFoot"><span class="help">${icon('info',15)} 冲销会保留原记录，补发请使用新单号。</span><div class="paging" id="paging"></div></div>
    </section></div>`;
  pageActions('dispatch');
  bindSourceBar('dispatch');
  bind('newEvent',()=>recordDialog());
  let page=Math.max(0,Math.ceil(count/pageSize)-1);
  function update(){
    const start=page*pageSize;
    const list=r.steps.slice(start,start+pageSize);
    byId('graph').innerHTML=count?flowGraph(r,start,start+list.length):
      `<div class="noMoves">${icon('truck',38)}<b>尚无出库记录</b><p>登记首批发货后查看走势。</p></div>`;
    byId('journalRows').innerHTML=count?`<table class="traceTable" aria-label="出库事件日志">${ticketHead()}
      <tbody>${list.map((t,i)=>ticketLine(t,i+start,active)).join('')}</tbody></table>`:
      '<div class="emptyTable">可以导入出库日志，或直接在这里登记发货。</div>';
    work.querySelectorAll('[data-void]').forEach(el=>el.onclick=()=>recordDialog(r.steps[Number(el.dataset.void)]));
    work.querySelectorAll('[data-locate]').forEach(el=>el.onclick=()=>openSheets('dispatch',{role:'events',line:r.steps[Number(el.dataset.locate)].line}));
    byId('paging').innerHTML=pager(start,list.length,count,'笔');
    bindPager(change=>{page+=change;update()});
  }
  update();
}
pages.set('dispatch',{
  title:'分批出库',icon:'truck',subtitle:'按单号回放发货与冲销，核对每一步的有效已发量。',
  mount:mountJournal,exportMenu:()=>deskExport('dispatch'),
  preparePrint(){
    const desk=getDesk('dispatch'),r=desk.report,active=new Set(r.active);
    byId('print-audit').innerHTML=`<p>${esc(desk.origin)}　${esc(r.sku)} · ${esc(r.revision)}　应发 ${r.expected} 件　有效已发 ${r.sent} 件　欠发 ${r.remaining} 件　超发 ${r.excess} 件</p>
      <table class="paperGrid">${ticketHead(true)}<tbody>${r.steps.map((step,i)=>ticketLine(step,i,active,true)).join('')}</tbody></table>`;
  }
});
