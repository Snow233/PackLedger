// Verify real program output against the exact bridge embedded in PackLedger.html.
import assert from 'node:assert/strict';
import {spawnSync} from 'node:child_process';
import {readFileSync} from 'node:fs';
import {createRequire} from 'node:module';
const js = [process.execPath,'_build/js/debug/build/cmd/audit/audit.js'];
const native = ['_build/native/debug/build/cmd/audit/audit.exe'];
const {audit,recheck} = createRequire(import.meta.url)('../../_build/js/release/build/web/web.js');
function call(command, args, exit, input='') {
  const res = spawnSync(command[0],[...command.slice(1),...args],
    {input,encoding:'utf8',maxBuffer:16*1024*1024});
  assert.ifError(res.error);
  assert.equal(res.status,exit,(res.stderr || res.stdout).slice(0,300));
  return res;
}
const text = file => readFileSync(file,'utf8');
// Test the exact CSV excerpts a reader can copy out of the command reference.
const examples=Array.from(text('cmd/audit/README.md').matchAll(/^```csv\n(.*?)\n```$/gms),m=>m[1]);
assert.equal(examples.length,3);
const [orderRow,stagedRow,logRows]=examples;
const one=JSON.parse(call(js,['--text','order',orderRow,stagedRow],1).stdout);
assert.equal(one.rows[0].delta,-12);
assert.equal(one.rows[0].code,'short');
const log=JSON.parse(call(js,['--text','dispatch',orderRow,logRows],1).stdout);
assert.deepEqual(log.steps.map(t=>t.sent),[84,144,144,84]);
assert.equal(log.remaining,156);
const dock=text('examples/orders/staged.csv').split('\n')[4];
assert.equal(stagedRow.split('\n')[1],dock);
assert.ok(text('web/README.md').includes('\n'+dock+'\n'));
for (const [mode,files,code] of [
  ['order',['orders/orders','orders/staged'],1],
  ['order',['orders/orders','orders/verified'],0],
  ['order',['orders/orders','orders/exceptions'],1],
  ['recheck-order',['orders/orders','orders/staged','orders/verified'],0],
  ['recheck-order',['orders/orders','orders/exceptions','orders/verified'],1],
  ['recheck-inventory',['inventory/catalog','inventory/book','inventory/counted','inventory/counted'],1],
  ['inventory',['inventory/catalog','inventory/book','inventory/counted'],1],
  ['dispatch',['dispatch/orders','dispatch/events'],1],
]) {
  const names = files.map(f=>'examples/'+f+'.csv');
  const data = names.map(text);
  const report = JSON.parse(call(js,[mode,...names],code).stdout);
  function bridge(format) {
    if (mode==='recheck-order') return recheck('order',data[0],'',data[1],data[2],format);
    if (mode==='recheck-inventory') return recheck('inventory',...data,format);
    return audit(mode,data[0],data[1],data[2]??'',format);
  }
  assert.deepEqual(JSON.parse(bridge('json')),report);
  assert.deepEqual(JSON.parse(call(native,['--text',mode,...data],code).stdout),report);
  assert.deepEqual(JSON.parse(call(js,[mode,'-',...names.slice(1)],code,data[0]).stdout),report);
  const csv = call(js,['--csv',mode,...names],code).stdout;
  assert.equal(csv,bridge('csv'));
  assert.equal(csv,call(native,['--csv','--text',mode,...data],code).stdout);
  assert.ok(csv.startsWith('\ufeff') && csv.endsWith('\r\n'));
  if (mode==='order' && files[1]==='orders/staged') {
    assert.deepEqual(report.rows.map(x=>x.code),['short','extra','packaging','ok','ok','ok']);
    assert.equal(report.rows.reduce((n,r)=>n+r.delta,0),0);
    assert.equal(report.blocked,3);
  }
  if (mode==='order' && code===0) assert.equal(report.matched,6);
  if (mode==='inventory') assert.deepEqual(report.rows.map(r=>r.code),
    ['short','ok','extra','uncounted','short','ok','unexpected']);
  if (mode==='recheck-order') {
    assert.equal(report.current_blocked,0);
    assert.equal(report.removed,code===0?0:1);
    assert.equal(report.clear,code===0);
    if(code===0) assert.equal(report.resolved,3);
  }
  if (mode==='recheck-inventory') {
    assert.equal(report.pending,5);
    assert.equal(report.resolved,0);
  }
  if (mode==='dispatch') assert.deepEqual(report.steps.map(t=>t.sent),[84,144,144,84]);
}
const file = 'examples/orders/orders.csv';
assert.equal(JSON.parse(call(js,['order',file,'-'],2,Buffer.from([255])).stdout).error.input,2);
assert.equal(JSON.parse(call(js,['order',file,'missing.csv'],2).stdout).error.code,'input');
assert.equal(JSON.parse(call(js,['order','-','-'],2).stdout).error.code,'usage');
const malformed=call(js,['--csv','order',file,'-'],2,'sku,revision,cases,boxes,pieces\nA,v2,,0,0');
assert.equal(malformed.stdout,'');
assert.equal(JSON.parse(malformed.stderr).errors[0].line,2);
const many='sku,revision,cases,boxes,pieces\n'+Array.from({length:4096},(_,i)=>'K'+i+',v2,1,0,0').join('\n');
const big=JSON.parse(call(js,['order',file,'-'],1,many).stdout);
assert.equal(big.rows.length,4102);
assert.equal(big.rows.at(-1).sku,'K4095');
console.log('All audits and recounts agree across stand-alone native, Node, pipes and the offline browser bridge.');
