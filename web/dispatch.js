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
  return ticket.effect==='replay'?'重复未计':ticket.effect==='reversed'?'已冲销':'已计入';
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
    <p>${r.remaining?'还差 '+fmt(r.remaining)+' 件，按现有规格可装成 '+esc(r.outstanding):r.excess?'已超发 '+fmt(r.excess)+' 件，先查出库单号和发货数量。':'已发件数和订单相符。'}</p>`;
  const editor=reversing?
    `<p>冲销 <b>${esc(undo.id)}</b> 后，累计已发会减去 ${fmt(undo.delta)} 件。日志会保留原单，在末尾另记一笔冲销。</p>`:
    `<div class="draftFields"><label class="field"><span>出库单号</span><input id="newTicket" autocomplete="off" value="${nextTicket(r)}" maxlength="120"></label>
      <div class="sendAmounts">${labelNumber('sendCases','整箱','0','箱')}${labelNumber('sendBoxes','独立内盒','0','盒')}${labelNumber('sendPieces','散件','0','件')}</div></div>`;
  showDialog(reversing?'整笔冲销':'登记一笔发货',`<div class="ticketEdit"><div class="detailCallout">${info}</div>${editor}
    <p class="help">${reversing?'重新登记请另开单号。':'只填这次实际发出的货。箱内的盒和件不用再填。'}这里只改当前底稿。</p>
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
      if([...r.active,...r.voided].includes(id)) return reject('这个单号已用过，请给这批货另开单号。');
      if([cases,boxes,pieces].every(x=>/^0+$/.test(x))) return reject('箱、盒和散件全是 0，请填这批发出的数量。');
      record={action:'send',id,sku:r.sku,revision:r.revision,cases,boxes,pieces};
      checkFields(modal);
    }
    const proposed={...data,events:appendTicket(data.events,record)};
    try {
      const report=evaluateDesk('dispatch',proposed);
      if(report.errors) return reject(report.errors[0].message);
      installDesk('dispatch',proposed,report,sample?'已编辑样单':'本地日志',sample,reversing?'已冲销，原单仍在日志中。':'发货已记入当前底稿。');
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
  return `<div class="chartTop"><b>累计发货件数</b><span>${start?'第 '+(start+1)+'–'+end+' 笔':'第 1–'+end+' 笔'} · 件</span></div>
    <svg viewBox="0 0 506 158" class="flowGraph" role="img" aria-label="${esc('每笔登记后的累计件数 '+allDeltas)}">
      <defs><linearGradient id="flowShade" x1="0" x2="0" y1="0" y2="1"><stop stop-color="#6597f8" stop-opacity=".34"/><stop offset="1" stop-color="#6597f8" stop-opacity=".04"/></linearGradient></defs>
      <path d="M24 128H478M24 79H478M24 31H478" stroke="#dfe8f5" fill="none"/>
      <path d="M24 ${target}H478" stroke="#179078" stroke-width="1.6" stroke-dasharray="5 5"/>
      <text x="24" y="${target-8}" font-size="12" fill="#126e5c">应发 ${fmt(r.expected)}</text>
      <path d="${shape} V128 H24Z" fill="url(#flowShade)"/>
      <path d="${shape}" fill="none" stroke="#2f65db" stroke-width="2.5" stroke-linejoin="round"/>
      <circle cx="24" cy="${y(before)}" r="3.3" fill="#3161bd"/>${dots}
      <g font-size="12" fill="#54709c"><text x="24" y="148">起始 ${fmt(before)}</text><text x="${endX}" y="148" text-anchor="end">累计 ${fmt(finalValue)}</text></g>
    </svg>`;
}
function ticketHead(print=false) {
  return `<thead><tr><th>行</th><th>出库单号</th><th>类型</th><th>发货包装</th>
    <th class="num">本笔增减</th><th class="num">累计已发</th><th>处理结果</th>${print?'':'<th>操作</th>'}</tr></thead>`;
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
  const verdict=r.excess?'超发 '+fmt(r.excess)+' 件':r.remaining?'尚欠 '+fmt(r.remaining)+' 件':'已发齐';
  const note=r.excess?'累计已发超过订单数量，请查出库单号和每批件数。':r.remaining?'剩下的货可装成 '+r.outstanding+'。':'已发件数与订单相符。';
  const count=r.steps.length;
  work.innerHTML=`<div class="desk">
    <div class="flowBanner"><div class="dispatchSummary">
      <div class="journalHeader"><h2>${esc(r.sku)} <small>${esc(r.revision)}</small></h2>${badge(tone,verdict)}</div>
      <div class="flowStats"><span>累计已发 <strong>${fmt(r.sent)}</strong> 件</span><span>应发 <b>${fmt(r.expected)}</b> 件</span></div>
      <p>${esc(note)}</p>
      <div class="journalNumbers"><span>有效单号 <b>${fmt(r.active.length)}</b></span><span>已冲销 <b>${fmt(r.voided.length)}</b></span><span>重复记录 <b>${fmt(r.replays)}</b></span></div>
    </div><div id="graph" class="chart"></div></div>
    <section class="panel auditPanel">${sourceBar('dispatch')}
      <div class="tableTools" id="tableTop"><h2>出库明细 <small>${fmt(count)} 笔</small></h2>
      <button id="newEvent" class="button small primary">${icon('add',16)}登记发货</button></div>
      <div id="journalRows"></div>
      <div class="tableFoot"><span class="help">${icon('info',15)} 冲销后原单留在日志里，补发请另开单号。</span><div class="paging" id="paging"></div></div>
    </section></div>`;
  pageActions('dispatch');
  bindSourceBar('dispatch');
  bind('newEvent',()=>recordDialog());
  let page=Math.max(0,Math.ceil(count/pageSize)-1);
  function update(){
    const start=page*pageSize;
    const list=r.steps.slice(start,start+pageSize);
    byId('graph').innerHTML=count?flowGraph(r,start,start+list.length):
      `<div class="noMoves">${icon('truck',38)}<b>尚无出库记录</b><p>登记第一笔后，这里会显示累计件数。</p></div>`;
    byId('journalRows').innerHTML=count?`<table class="traceTable" aria-label="出库事件日志">${ticketHead()}
      <tbody>${list.map((t,i)=>ticketLine(t,i+start,active)).join('')}</tbody></table>`:
      '<div class="emptyTable">点「登记发货」补第一笔，也可以导入已有日志。</div>';
    work.querySelectorAll('[data-void]').forEach(el=>el.onclick=()=>recordDialog(r.steps[Number(el.dataset.void)]));
    work.querySelectorAll('[data-locate]').forEach(el=>el.onclick=()=>openSheets('dispatch',{role:'events',line:r.steps[Number(el.dataset.locate)].line}));
    byId('paging').innerHTML=pager(start,list.length,count,'笔');
    bindPager(change=>{page+=change;update()});
  }
  update();
}
pages.set('dispatch',{
  title:'分批出库',icon:'truck',subtitle:'每笔发货和冲销都按单号记。同一张单原样重传只算一次。',
  mount:mountJournal,exportMenu:()=>deskExport('dispatch'),
  preparePrint(){
    const desk=getDesk('dispatch'),r=desk.report,active=new Set(r.active);
    byId('print-audit').innerHTML=`<p>${esc(desk.origin)}　${esc(r.sku)} · ${esc(r.revision)}　应发 ${r.expected} 件　累计已发 ${r.sent} 件　欠发 ${r.remaining} 件　超发 ${r.excess} 件</p>
      <table class="paperGrid">${ticketHead(true)}<tbody>${r.steps.map((step,i)=>ticketLine(step,i,active,true)).join('')}</tbody></table>`;
  }
});
