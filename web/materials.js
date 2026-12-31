const capIds = ['demand','factor1','factor2','crates','cartons','singles'];
const initialSupply = ['200','3','4','15','4','2'];
const supplyModes = {loose:'允许散件',boxes:'最小到盒',cases:'只发整箱'};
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
  tell('已带入应发量和包装规格，请按现有库存调整上限。');
}
function supplyAction(row) {
  if (row.unit === 'piece') return '散件上限放宽 ' + fmt(row.add) + ' 件';
  return '增加 ' + fmt(row.add) + ' 个' + (row.unit==='箱'?'整箱':'内盒');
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
  const status = missing?badge('warn','还剩 ' + fmt(r.remaining) + ' 件未装'):badge('ok','可全部装入');
  const view = plate({
    label:'当前可装',total:r.assigned,pack:r.pack,
    note:`需求 ${fmt(r.total)} 件 · 每箱 ${fmt(r.size)} 件`,status
  });
  let body;
  if (!missing) {
    body = `<div class="complete">${icon('good',34)}<h3>现有包装足够</h3>
      <p>${esc(r.pack.label)}，共 ${fmt(r.total)} 件。</p></div>`;
  } else if (!r.alternatives.length) {
    body = `<div class="complete warnText">${icon('alert',30)}<h3>只补一种包装仍无法装完</h3>
      <p>请核对可用包装和交付限制。若要放宽最小包装，先和客户确认。</p></div>`;
  } else {
    body = `<p class="help">以下方案任选一条即可装完。放宽散件上限需先确认交付条件。</p><div class="options">
      ${r.alternatives.map((row,i)=>`<button data-topup="${i}">
        <span><b>${supplyAction(row)}</b><small>新上限 ${fmt(row.limit)} ${row.unit==='piece'?'件':row.unit}　·　${esc(row.pack.label)}</small></span>
        <span class="blue">试用${icon('right',16)}</span></button>`).join('')}</div>`;
  }
  area.innerHTML = view + `<section class="panel remedies">
    <div class="panelHead"><h2>${missing?'补料方案':'分装结果'}</h2>
    ${lastSupply?`<button id="undo" class="quiet blue">${icon('reset',15)}撤回试用</button>`:''}</div>${body}</section>`;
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
  title:'包材试配',icon:'supplies',subtitle:'按可用整箱、独立内盒和散件上限分装，比较最少补料方案。',
  mount() {
    const [n,a,b,c,d,e] = supply.inputs;
    work.innerHTML = `<div class="columns">
      <section class="panel inputs">
        <div class="panelHead"><h2>分装参数</h2>${resetButton('恢复缺料样单')}</div>
        <div class="fieldGroup"><h3>${icon('box',17)}分装需求</h3>
          ${labelNumber('demand','需求件数',n,'件')}
          <div class="pair">${labelNumber('factor1','每盒件数',a,'件',1)}${labelNumber('factor2','每箱盒数',b,'盒',1)}</div>
        </div>
        <div class="fieldGroup"><h3>${icon('supplies',17)}可用包装</h3>
          <label class="field"><span>交付限制</span><select id="mode">${Object.entries(supplyModes).map(([k,v])=>`<option value="${k}" ${k===supply.mode?'selected':''}>${v}</option>`).join('')}</select></label>
          <div class="pair">${labelNumber('crates','可用整箱',c,'箱')}${labelNumber('cartons','可用内盒',d,'盒')}</div>
          ${labelNumber('singles','散件上限',e,'件')}
          <p class="help">整箱包含箱内全套包装。可用内盒仅填整箱之外能单独使用的数量。</p>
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
