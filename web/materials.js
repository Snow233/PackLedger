const capIds = ['demand','factor1','factor2','crates','cartons','singles'];
const initialSupply = ['200','3','4','15','4','2'];
const supplyModes = {loose:'允许散件',boxes:'只发整箱或整盒',cases:'只发整箱'};
let supply = {inputs:initialSupply.slice(), mode:'loose'};
let budget;
let lastSupply;
function useInMaterials(item) {
  supply = {
    inputs:[String(item.after),...trial.inputs.slice(2,4),...supply.inputs.slice(3)],
    mode:trial.key==='loose'?'loose':'cases'
  };
  lastSupply = null;
  choose('materials');
  tell('已带入订单数量和包装规格。请填手头还有多少箱子和内盒。');
}
function supplyAction(row) {
  if (row.unit === 'piece') return '多带 ' + fmt(row.add) + ' 个散件';
  return '补 ' + fmt(row.add) + (row.unit==='箱'?' 套整箱包装':' 个内盒');
}
function packingHint(mode,total,caseSize,boxSize) {
  const whole=mode==='cases';
  const factor=whole?caseSize:boxSize;
  const unit=whole?'箱':'盒';
  const rest=total%factor;
  if(mode!=='loose' && rest) {
    const filled=Math.floor(total/factor);
    const fit=filled?`也只能装满 ${fmt(filled)} ${unit}，还剩 ${fmt(rest)} 件`:`连一${unit}也装不满`;
    return `每${unit}装 ${fmt(factor)} 件。就算${whole?'箱子':'内盒'}够用，${fmt(total)} 件${fit}。请确认能否拆包或换规格。`;
  }
  return '单独补一种包装还装不完。请按现有库存调整箱子和内盒的数量。';
}
function renderMaterials() {
  supply.inputs = values(capIds);
  supply.mode = byId('mode').value;
  byId('singles').disabled = supply.mode!=='loose';
  byId('cartons').disabled = supply.mode==='cases';
  checkFields(work);
  budget = JSON.parse(core.materials(...supply.inputs,supply.mode));
  const r = budget;
  validate(!r.error);
  const area = byId('result');
  if (r.error) {
    area.innerHTML = problemPanel(r.error);
    return;
  }
  const missing = Boolean(r.remaining);
  const status = missing?badge('warn','还剩 ' + fmt(r.remaining) + ' 件没装下'):badge('ok','能装完');
  const view = plate({
    label:'当前可装',total:r.assigned,pack:r.pack,
    note:`需求 ${fmt(r.total)} 件 · 每箱 ${fmt(r.size)} 件`,status
  });
  let body;
  if (!missing) {
    body = `<div class="complete">${icon('good',34)}<h3>现有包装够用</h3>
      <p>${esc(r.pack.label)}，共 ${fmt(r.total)} 件。</p></div>`;
  } else if (!r.alternatives.length) {
    body = `<div class="complete warnText">${icon('alert',30)}<h3>为什么还有货没装下？</h3>
      <p>${packingHint(supply.mode,r.total,r.size,Number(supply.inputs[1]))}</p></div>`;
  } else {
    body = `<p class="help">选一种就能装完。${r.alternatives.some(row=>row.unit==='piece')?'多带散件前，请先问客户能否接收。':''}</p><div class="options">
      ${r.alternatives.map((row,i)=>`<button data-topup="${i}">
        <span><b>${supplyAction(row)}</b><small>${row.unit==='piece'?'散件上限改为':'补到'} ${fmt(row.limit)} ${row.unit==='piece'?'件':row.unit}　·　${esc(row.pack.label)}</small></span>
        <span class="blue">试算${icon('right',16)}</span></button>`).join('')}</div>`;
  }
  area.innerHTML = view + `<section class="panel remedies">
    <div class="panelHead"><h2>${missing?'补料方案':'分装结果'}</h2>
    ${lastSupply?`<button id="undo" class="quiet blue">${icon('reset',15)}还原数量</button>`:''}</div>${body}</section>`;
  area.querySelectorAll('[data-topup]').forEach(b=>b.onclick=()=>{
    const row = r.alternatives[Number(b.dataset.topup)];
    lastSupply = supply.inputs.slice();
    byId({'箱':'crates','盒':'cartons',piece:'singles'}[row.unit]).value = row.limit;
    renderMaterials();
    byId('undo').focus({preventScroll:true});
  });
  if (lastSupply) bind('undo',()=>{
    supply.inputs = lastSupply;
    lastSupply = null;
    choose('materials');
  });
}
pages.set('materials',{
  title:'包材试配',icon:'supplies',subtitle:'填入现有包装数量，看看能装多少，还缺几个箱子或内盒。',
  mount() {
    const [n,a,b,c,d,e] = supply.inputs;
    work.innerHTML = `<div class="columns">
      <section class="panel inputs">
        <div class="panelHead"><h2>装箱条件</h2>${resetButton('恢复缺料样单')}</div>
        <div class="fieldGroup"><h3>${icon('box',17)}要装的货</h3>
          ${labelNumber('demand','需求件数',n,'件')}
          <div class="pair">${labelNumber('factor1','每盒件数',a,'件',1)}${labelNumber('factor2','每箱盒数',b,'盒',1)}</div>
        </div>
        <div class="fieldGroup"><h3>${icon('supplies',17)}可用包装</h3>
          <label class="field"><span>交付限制</span><select id="mode">${Object.entries(supplyModes).map(([k,v])=>`<option value="${k}" ${k===supply.mode?'selected':''}>${v}</option>`).join('')}</select></label>
          <div class="pair">${labelNumber('crates','可用整箱',c,'箱')}${labelNumber('cartons','可用内盒',d,'盒')}</div>
          ${labelNumber('singles','散件上限',e,'件')}
          <p class="help">整箱按一套算，箱内的盒子已经配齐。「可用内盒」只填另外能用的盒子。</p>
        </div>
      </section><div id="result" class="result"></div></div>`;
    const refresh = ()=>{ lastSupply=null; renderMaterials(); };
    bind('reset',()=>{ supply={inputs:initialSupply.slice(),mode:'loose'}; lastSupply=null; choose('materials'); });
    for (const id of capIds) byId(id).addEventListener('input',refresh);
    byId('mode').addEventListener('change',refresh);
    renderMaterials();
  },
  report() {
    if (budget.error) return;
    const [total,inner,outer,cases,boxes,pieces] = supply.inputs.map(Number);
    return [
      ['需求件数','每盒件数','每箱盒数','交付限制','可用整箱','可用内盒','散件上限'],
      [total,inner,outer,supplyModes[supply.mode],cases,supply.mode==='cases'?'禁用':boxes,supply.mode==='loose'?pieces:'禁用'],
      ['当前装法','可装件数','未装件数'],[budget.pack.label,budget.assigned,budget.remaining],
      ['独立备选方案','新上限','替代装法'],
      ...budget.alternatives.map(a=>[supplyAction(a),a.limit,a.pack.label])
    ];
  }
});
