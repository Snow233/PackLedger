// Draw the README example from the same allow-listed manifests and MoonBit
// code used by the workbench. Run node web/build.mjs before this script.
import {readFileSync, writeFileSync} from 'node:fs';
import {runInNewContext} from 'node:vm';
import {createRequire} from 'node:module';
import assert from 'node:assert/strict';
const read=name=>readFileSync(name,'utf8');
const {audit}=createRequire(import.meta.url)('../_build/js/release/build/web/web.js');
const sample=JSON.parse(audit('order',read('examples/orders/orders.csv'),
  read('examples/orders/staged.csv'),'','json'));
const faults=sample.rows.filter(row=>row.code!=='ok');
const total=key=>sample.rows.reduce((a,b)=>a+b[key],0);
assert.deepEqual(faults.map(r=>r.code),['short','extra','packaging']);
assert.equal(total('expected'),total('actual'));
assert.equal(total('actual'),714);
assert.deepEqual(faults.map(r=>[r.proposed,r.observed]),[['20 箱','19 箱'],['10 箱','11 箱'],['4 箱','16 盒']]);
const esc=s=>String(s).replaceAll('&','&amp;').replaceAll('<','&lt;').replaceAll('>','&gt;');
const scene=runInNewContext(read('web/illustrations.js')+'\n'+read('web/desk-art.js')+'\ndeskScene(false)')
  .replace('<svg viewBox','<svg x="563" y="31" width="478" height="226" viewBox');
const issueLines=faults.map((r,i)=>{
  const y=159+i*41, value=r.delta<0?'−'+Math.abs(r.delta):r.delta?'+'+r.delta:'0';
  const color=r.delta<0?'#b73737':r.delta?'#a45200':'#50617d';
  return `    <g transform="translate(0 ${y})">
      <text font-weight="640" x="42">${esc(r.sku)}</text>
      <text x="226" text-anchor="end">${r.expected}</text><text x="311" text-anchor="end">${r.actual}</text>
      <text x="390" text-anchor="end" font-weight="670" fill="${color}">${value}</text>
      <text x="439" font-size="16" font-weight="600" fill="#974b07">${esc(r.title)}</text>
    </g>`;
}).join('\n');
const svg=`<svg xmlns="http://www.w3.org/2000/svg" width="1040" height="280" viewBox="0 0 1040 280" role="img" aria-labelledby="title desc">
  <title id="title">六种饮料的装车清单</title>
  <desc id="desc">两张表各有 ${total('actual')} 件。橙汁少一箱，苏打多一箱。乌龙茶应发 ${esc(faults[2].proposed)}，仓库记了 ${esc(faults[2].observed)}。</desc>
  <defs>
    <linearGradient id="sky" x2="1" y2=".25"><stop stop-color="#f9fbff"/><stop offset=".5" stop-color="#f3f7ff"/><stop offset="1" stop-color="#ddeaff"/></linearGradient>
    <pattern id="tiles" width="68" height="30" patternUnits="userSpaceOnUse"><path d="M0 0 68 30M0 30 68 0" stroke="#6d92c3" stroke-width=".85" opacity=".19"/></pattern>
    <clipPath id="paper"><rect x="1" y="1" width="1038" height="278" rx="19"/></clipPath>
  </defs>
  <g clip-path="url(#paper)" font-family="Inter, -apple-system, BlinkMacSystemFont, 'PingFang SC', 'Microsoft YaHei', Arial, sans-serif" fill="#193665" font-size="18">
    <rect width="1040" height="280" fill="url(#sky)"/>
    <path fill="url(#tiles)" d="M555 280 1040 55V280Z"/>
    <text x="42" y="41" font-size="16" fill="#425f8b" font-weight="570">装车样单　/　${sample.rows.length} 种商品中有 ${sample.blocked} 种待查</text>
    <text x="41" y="86" font-size="32" font-weight="720">应发 ${total('expected')} 件，已备 ${total('actual')} 件</text>
    <g font-size="15" fill="#567095">
      <text x="42" y="123">商品</text><text x="226" text-anchor="end" y="123">应发</text>
      <text x="311" text-anchor="end" y="123">已备</text><text x="390" text-anchor="end" y="123">差额</text>
      <text x="439" y="123">核对结果</text>
    </g>
    <path d="M42 133H542M42 174H542M42 215H542" fill="none" stroke="#d8e1ee"/>
${issueLines}
    ${scene}
  </g>
  <rect x="1" y="1" width="1038" height="278" rx="19" fill="none" stroke="#dce6f6"/>
</svg>
`;
const path='docs/review-example.svg';
if(process.argv.includes('--check')) {
  assert.ok(read(path)===svg,'Run node scripts/render_example.mjs to update the sample');
  console.log('README illustration agrees with the embedded loading example.');
} else writeFileSync(path,svg);
