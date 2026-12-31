// Exercise the exact published JS, including the MoonBit bridge. Stop before
// attaching listeners. No simulated clicks, external packages or web requests.
import {readFileSync} from 'node:fs';
import {runInNewContext} from 'node:vm';
import assert from 'node:assert/strict';

const html=readFileSync('_build/offline/PackLedger.html','utf8');
const [source,boot]=html.split('<script>')[1].split('// Start the interactive page');
assert.ok(boot?.includes('window.addEventListener'));
assert.match(html,/default-src 'none'/);
assert.doesNotMatch(html, /(?:\/Users\/|\/home\/|\.tools\/|https?:\/\/127\.0\.0\.1)/);
assert.ok(html.includes('MoonBit Core') && html.includes('MIT License'));
const desk=runInNewContext(source+`
  ({pages,fixtures,sampleTables,evaluateDesk,getDesk,workbook,restoreSource,
    auditRaw,validateSize,headingOf,countTable,normText,checkLine,ticketLine,
    appendTicket,nextTicket,trialSheets,reviewBanner,flowGraph,pager,
    evaluateChoices,exactInputs,choiceSheet,versionPreview,compareReadings,
    recountBar,recountLine,recountNote,packingHint,fieldGuide,sheetHelp,reviewNote})`,
  {TextEncoder,document:{getElementById:()=>null}});
const {sampleTables,evaluateDesk,getDesk,workbook,restoreSource,appendTicket}=desk;
assert.deepEqual([...desk.pages.keys()].sort(),['conversion','dispatch','inventory','materials','review']);
assert.equal(Object.keys(desk.fixtures).length,9);
assert.match(desk.packingHint('cases',200,12,3),/每箱装 12 件。就算箱子够用，200 件也只能装满 16 箱，还剩 8 件/);
assert.doesNotMatch(desk.packingHint('cases',200,12,3),/内盒/);
assert.match(desk.packingHint('boxes',200,12,3),/每盒装 3 件。就算内盒够用，200 件也只能装满 66 盒，还剩 2 件/);
assert.match(desk.packingHint('boxes',2,12,3),/2 件连一盒也装不满/);
assert.match(desk.packingHint('cases',11,12,3),/11 件连一箱也装不满/);
assert.equal(desk.normText('\ufeffa\r\nb\rc\n'),'a\nb\nc\n');
assert.equal(desk.countTable('\nfirst\nx\n\ny\n'),2);
assert.throws(()=>desk.validateSize({orders:'箱'.repeat(1400000)}),/4 MiB/);
assert.throws(()=>desk.validateSize({orders:'header\n'+'x\n'.repeat(10001)}),/10,000/);
desk.validateSize({orders:'header\n'+'x\n'.repeat(10000)});

for (const [view,other] of [['review','inventory'],['inventory','dispatch'],['dispatch','review']]) {
  const example=getDesk(view), draft=workbook(view);
  for(const [role,sheet] of Object.entries(example.data)) {
    const fields=Array.from(desk.fieldGuide[role],row=>row[0]);
    assert.deepEqual(fields,desk.headingOf(sheet).split(','));
    const hint=desk.sheetHelp(view,role);
    for(const field of fields) assert.ok(hint.includes('<dt>'+field+'</dt>'));
    if(role==='orders') assert.match(hint,/boxes<\/dt><dd>每箱盒数/);
    if(['staged','book','counted','events'].includes(role)) assert.match(hint,/boxes<\/dt><dd>箱外的盒数/);
  }
  const copy=restoreSource(view,draft);
  assert.deepEqual(copy,example.data);
  assert.deepEqual(evaluateDesk(view,copy),example.report);
  assert.ok(desk.auditRaw(view,copy,'csv').startsWith('\ufeff'));
  assert.throws(()=>restoreSource(other,draft),/同类型/);
  assert.throws(()=>restoreSource(view,JSON.stringify(example.report)),/报告 JSON/);
  const wrong=JSON.parse(draft);
  wrong.sheets.unknown='unused';
  assert.throws(()=>restoreSource(view,JSON.stringify(wrong)),/同类型/);
  const role=Object.keys(copy)[0];
  copy[role]='';
  const result=evaluateDesk(view,copy);
  assert.equal(result.errors[0].source,role);
  assert.equal(workbook(view),draft); // invalid work cannot modify the live data
}
assert.throws(()=>restoreSource('review','...'),/JSON/);
const verified=evaluateDesk('review',sampleTables('review','verified'));
assert.equal(verified.matched,6);
assert.equal(verified.clear,true);
assert.match(desk.reviewBanner('review',verified),/备货与订单相符/);
const firstBanner=desk.reviewNote(false,getDesk('review').report);
assert.match(firstBanner,/两张表都是 714 件/);
assert.match(firstBanner,/少备 1 种，多备 1 种，包装不符 1 种/);
assert.match(desk.reviewNote(false,verified),/共 714 件/);
assert.match(desk.reviewNote(true,getDesk('inventory').report),/盘亏 2 项，盘盈 1 项，未盘点 1 项，账外记录 1 项/);
const incomplete=desk.reviewBanner('review',evaluateDesk('review',sampleTables('review','exceptions')));
assert.doesNotMatch(incomplete,/两张表都是/);
assert.match(incomplete,/版本不符/);
const outside=desk.reviewBanner('review',{rows:[{title:'<b>缺记录</b>',code:'missing'}],matched:0,blocked:1});
assert.match(outside,/&lt;b&gt;缺记录/);
assert.doesNotMatch(outside,/<b>缺记录/);
assert.equal(getDesk('inventory').report.blocked,5);
assert.match(desk.pager(24,4,28),/25–28 \/ 28/);

const uid='A "轻",<&>';
const order=['20','10','3','4','200'];
for (const policy of ['cases','loose','whole']) {
  const args=policy==='whole'?['18','10','3','4','180']:order;
  const expected={cases:240,loose:200,whole:180}[policy];
  const review=desk.trialSheets('review',args,policy,uid,'v1','v2');
  const row=evaluateDesk('review',review).rows[0];
  assert.equal(row.sku,uid);
  assert.equal(row.code,'missing');
  assert.equal(row.expected,expected);
  assert.equal(desk.countTable(review.staged),0);
  const markup=desk.checkLine('review',row,0);
  assert.ok(markup.includes('&quot;轻&quot;,&lt;&amp;&gt;') && !markup.includes(uid));
  const journal=desk.trialSheets('dispatch',args,policy,uid,'v1','v2');
  const empty=evaluateDesk('dispatch',journal);
  assert.equal(empty.sent,0);
  assert.equal(empty.remaining,expected);
  assert.equal(empty.steps.length,0);
}
const dispatch=sampleTables('dispatch');
const send={id:uid,action:'send',cases:'13',boxes:'0',pieces:'0',sku:'橙汁-01',revision:'v2'};
let report=evaluateDesk('dispatch',dispatch);
assert.equal(desk.nextTicket(report),'OUT-03');
dispatch.events=appendTicket(dispatch.events,send);
report=evaluateDesk('dispatch',dispatch);
assert.equal(report.sent,240);
assert.ok(report.clear);
assert.match(desk.flowGraph(report,0,5),/84、144、144、84、240/);
const ticket=desk.ticketLine(report.steps[4],4,new Set(report.active));
assert.ok(ticket.includes('&lt;&amp;&gt;') && !ticket.includes(uid));
dispatch.events=appendTicket(dispatch.events,{action:'void',id:uid});
report=evaluateDesk('dispatch',dispatch);
assert.equal(report.sent,84);
assert.equal(report.remaining,156);
assert.ok(report.voided.includes(uid));
for (const separator of ['\t',',']) {
  const fields=['pieces','boxes','id','revision','sku','action','cases'];
  const header=fields.map(f=>'"'+f+'"').join(separator);
  const events=appendTicket(appendTicket(header,send),{action:'void',id:uid});
  const trace=evaluateDesk('dispatch',{...dispatch,events});
  assert.equal(trace.steps[0].sent,156);
  assert.equal(trace.steps[1].id,uid);
  assert.equal(trace.sent,0);
}
console.log('Offline workbook round trips, sample isolation, plan handoff and journal editing passed.');

const packs=[['3','4'],['5','4'],['2','4']];
const limits=['7','4'];
const options=desk.evaluateChoices(order,packs,limits);
assert.equal(options.requested,200);
assert.ok(desk.versionPreview(options.versions[0],0).includes('需确认'));
assert.ok(!desk.versionPreview(options.versions[0],0).includes('data-use'));
assert.equal(desk.exactInputs(order,packs,options,0),null);
assert.equal(desk.exactInputs(order,packs,options,3),null);
assert.deepEqual([...desk.exactInputs(order,packs,options,1)],['20','10','5','4','200']);
assert.deepEqual([...desk.exactInputs(order,packs,options,2)],['20','10','2','4','200']);
const exportRows=desk.choiceSheet(packs,limits,options);
assert.equal(exportRows.length,5);
assert.deepEqual([...exportRows[2]],[200,7,4,1,3,4,12,17,204,4,'需确认']);
assert.ok(desk.evaluateChoices(order,Array(7).fill(['1','2']),limits).error);
const edge=desk.evaluateChoices(['2147483647','1'],[['1','2']],['1','1']);
assert.equal(edge.versions[0].overflowGap,1);
assert.equal(edge.versions[0].choices.length,1);
assert.match(desk.choiceSheet([['1','2']],['1','1'],edge).at(-1).at(-1),/计数上限/);
console.log('Carton options, exact transfer and tolerance export passed.');

const first=sampleTables('review');
const second=sampleTables('review','verified');
const unusual=sampleTables('review','exceptions');
const changed=JSON.parse(desk.compareReadings('review',first,second));
assert.ok(changed.clear);
assert.equal(changed.resolved,3);
assert.match(desk.recountBar(changed),/已解决 3 项/);
assert.match(desk.recountLine(changed.rows[2]),/16 盒.*4 箱/s);
assert.match(desk.compareReadings('review',first,second,'csv'),/上轮实物版本/);
const removed=JSON.parse(desk.compareReadings('review',unusual,second));
assert.equal(removed.current_blocked,0);
assert.equal(removed.clear,false);
assert.match(desk.reviewBanner('review',verified,removed),/1 项去向待查/);
assert.match(desk.reviewBanner('review',verified,removed),/<span>上轮有 1 项<\/span>这次没列出/);
const unlisted=removed.rows.find(item=>item.state==='removed');
assert.match(desk.recountLine(unlisted),/本轮未列/);
assert.match(desk.checkLine('review',unlisted.previous,1),/实物 v2/);
assert.doesNotMatch(desk.checkLine('review',unlisted.previous,1),/目标 v2/);
assert.equal(desk.compareReadings('review',first,{...second,orders:'another order'}),null);
const bins=sampleTables('inventory');
assert.equal(JSON.parse(desk.compareReadings('inventory',bins,bins)).pending,5);
assert.equal(desk.compareReadings('inventory',bins,{...bins,book:'new book'}),null);
assert.equal(desk.compareReadings('inventory',bins,{...bins,catalog:'new catalog'}),null);
assert.equal(desk.compareReadings('dispatch',dispatch,dispatch),null);
console.log('Independent recounts and changed-baseline safeguards passed.');
