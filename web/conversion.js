const samples = [
  ['换成大箱后还剩散件', ['20','10','3','4','200'], 'loose'],
  ['180 件刚好装满 15 箱', ['18','10','3','4','180'], 'whole'],
  ['改用小箱后多备了 45 件', ['15','12','2','4','165'], 'cases'],
  ['仍发 20 箱，仓库只备了 19 箱', ['20','10','3','4','228'], 'cases'],
];
const conditions = {
  cases: ['保留箱数','只发整箱'],
  loose: ['保留件数','允许拆包'],
  whole: ['保留件数','只发整箱'],
};
const orderFields = ['count','original','inner','outer','staged'];
let trial = {inputs: samples[0][1].slice(), key:'loose'};
let calculation;
function loadTrial(inputs, key) {
  trial = {inputs:inputs.slice(), key};
  choose('conversion');
}
function stockMessage(row) {
  const diff = row.stagedDelta;
  if (diff === 0) return '件数相符';
  return (diff<0 ? '少备 ' : '多备 ') + fmt(Math.abs(diff)) + ' 件';
}
function trialRow(key) {
  const item = calculation[key];
  const chosen = trial.key === key;
  const invalid = Boolean(item.error);
  const split = item.remainder !== undefined;
  const title = conditions[key];
  const info = split ? `余 ${fmt(item.remainder)} 件，还差 ${fmt(item.shortfall)} 件` : item.error || item.packed;
  const status = invalid ? badge('stop','计算超限') : split ? badge('warn','待确认') :
    badge(item.stagedDelta?'warn':'ok',stockMessage(item));
  return `<button type="button" class="comparisonRow" data-policy="${key}" aria-pressed="${chosen}">
    <span class="policyName"><i class="selector"></i><span>${title[0]}<small>${title[1]}</small></span></span>
    <span class="composition">${esc(info)}</span>
    <strong>${split||invalid?'—':fmt(item.after)+' 件'}</strong>
    <span class="change">${split||invalid?'—':signed(item.delta)+' 件'}</span>
    <span class="alignEnd">${status}</span></button>`;
}
function renderTrial() {
  trial.inputs = values(orderFields);
  calculation = JSON.parse(core.compare(...trial.inputs));
  const r = calculation;
  const ok = !r.error;
  validate(ok);
  byId('compareOptions').disabled=!ok;
  checkFields(work);
  byId('before').textContent = ok ? fmt(r.before) + ' 件' : '—';
  byId('factor').textContent = ok ? fmt(r.size) + ' 件 / 箱' : '—';
  if (!ok) {
    byId('result').innerHTML = problemPanel(r.error);
    return;
  }
  const item = r[trial.key];
  const blocked = item.after === undefined;
  const split = item.remainder !== undefined;
  const note = split ? `剩 ${fmt(item.remainder)} 件装不满一箱，还差 ${fmt(item.shortfall)} 件` :
    item.error || (item.delta ? '比原单' + (item.delta>0?'多 ':'少 ') + fmt(Math.abs(item.delta)) + ' 件' : '件数与原单相同');
  const view = plate({
    label: conditions[trial.key].join(' · ') + (blocked?'':'　应发'),
    total:item.after, pack:item.pack || r.loose.pack, note, blocked,
    status: blocked ? badge('warn', split ? '请确认能否拆包':'请查箱数和规格') :
      badge(item.stagedDelta?'warn':'ok',stockMessage(item))
  });
  const focused = document.activeElement?.dataset.policy;
  byId('result').innerHTML = view + `<section class="panel compare">
    <div class="panelHead"><h2>三种发法</h2><button class="quiet blue" id="explain">${icon('measure',16)}查看计算过程</button></div>
    <div class="comparisonRow comparisonHead" aria-hidden="true"><span>发货要求</span><span>分装明细</span><span>应发量</span><span>较原单</span><span class="alignEnd">备货核对</span></div>
    <div class="comparisonList">${Object.keys(conditions).map(trialRow).join('')}</div>
    <div class="panelFoot"><span>${icon('info',16)}${blocked?(split?'点「比选箱规」试试其他箱子。':'件数超出上限，无法创建底稿。'):'这里只比件数。包装请看「装车复核」。'}</span>
    <div class="links"><button id="trySupply" class="button small" ${blocked?'disabled':''}>试配包材 ${icon('arrow',15)}</button><span id="handoff"></span></div></div></section>`;
  for (const row of work.querySelectorAll('button[data-policy]')) {
    row.onclick = () => {
      trial.key = row.dataset.policy;
      renderTrial();
    };
    if (focused === row.dataset.policy) row.focus({preventScroll:true});
  }
  bind('explain',showMath);
  bind('trySupply',()=>useInMaterials(item));
  if (!blocked) offerTrial(item);
}
function showMath() {
  const [count,old,inner,outer,staged] = trial.inputs.map(Number);
  const r = calculation, item = r[trial.key];
  const rows = [['原单件数',`${fmt(count)} 箱 × ${fmt(old)} 件 = ${fmt(r.before)} 件`],
    ['新箱规',`${fmt(outer)} 盒 × ${fmt(inner)} 件 = ${fmt(r.size)} 件 / 箱`]];
  if (item.pack) {
    const p = item.pack;
    rows.push(['应发件数',`${fmt(p.cases)} × ${fmt(r.size)} + ${fmt(p.boxes)} × ${fmt(inner)} + ${fmt(p.pieces)} = ${fmt(item.after)} 件`],
      ['订单变化',`应发 ${fmt(item.after)} − 原单 ${fmt(r.before)} = ${signed(item.delta)} 件`],
      ['备货差额',`已备 ${fmt(staged)} − 应发 ${fmt(item.after)} = ${signed(item.stagedDelta)} 件`]);
  } else {
    rows.push(['整箱判断',item.error || `${fmt(r.before)} ÷ ${fmt(r.size)} 余 ${fmt(item.remainder)} 件，再加 ${fmt(item.shortfall)} 件能凑一箱。`]);
  }
  showDialog('计算过程',`<p>${conditions[trial.key].join(' · ')}</p><dl class="facts">${rows.map(([k,v])=>`<div><dt>${k}</dt><dd>${esc(v)}</dd></div>`).join('')}</dl>
    <p>${item.pack?'订单变化按原单算，备货差额按应发量算。备货差额小于零时还要补货。':item.remainder!==undefined?'只收整箱时，剩下的货怎么发要先和客户商量。':'请检查原单箱数和新包装规格。'}</p>`);
}
function showSamples() {
  showDialog('载入样单',`<p>选一张样单，会替换当前填写的数量和包装规格。</p><div class="options">${samples.map(([name,data],i)=>
    `<button data-sample="${i}"><span><b>${name}</b><small>原单 ${data[0]} 箱 × ${data[1]} 件　新箱每盒 ${data[2]} 件，共 ${data[3]} 盒</small></span>${icon('right')}</button>`).join('')}</div>`);
  modal.querySelectorAll('[data-sample]').forEach(b=>b.onclick=()=>{
    const [,data,key] = samples[Number(b.dataset.sample)];
    modal.close();
    loadTrial(data,key);
  });
}
pages.set('conversion',{
  title:'换箱试算',icon:'convert',subtitle:'箱数不变和件数不变，分别要备多少货？',
  mount() {
    const [n,old,inner,outer,staged] = trial.inputs;
    byId('actions').innerHTML = `<button id="examples" class="button">${icon('docs',16)}载入样单${icon('down',14)}</button>`;
    bind('examples',showSamples);
    work.innerHTML = `<div class="columns">
      <section class="panel inputs">
        <div class="panelHead"><h2>订单和备货</h2>${resetButton('恢复初始样单')}</div>
        <div class="fieldGroup"><h3>${icon('docs',17)}原订单</h3>
          <div class="pair">${labelNumber('count','原单箱数',n,'箱')}${labelNumber('original','原来每箱件数',old,'件',1)}</div>
          <div class="subtotal"><span>原单合计</span><b id="before"></b></div>
        </div>
        <div class="fieldGroup"><div class="choosePack"><h3>${icon('box',17)}新包装</h3><button id="compareOptions" class="quiet blue">比选箱规 ${icon('right',14)}</button></div>
          <div class="pair">${labelNumber('inner','每盒件数',inner,'件',1)}${labelNumber('outer','每箱盒数',outer,'盒',1)}</div>
          <div class="subtotal"><span>新箱规</span><b id="factor"></b></div>
        </div>
        <div class="fieldGroup"><h3>${icon('warehouse',17)}仓库备货</h3>
          ${labelNumber('staged','已备件数',staged,'件')}
        </div>
      </section>
      <div id="result" class="result"></div></div>`;
    bind('compareOptions',compareOptions);
    bind('reset',()=>loadTrial(samples[0][1],samples[0][2]));
    for (const id of orderFields) byId(id).addEventListener('input',renderTrial);
    renderTrial();
  },
  report() {
    const r = calculation;
    if (r.error) return;
    return [
      ['原箱数','原每箱件数','每盒件数','每箱盒数','已备件数','原单件数','新每箱件数'],
      [...trial.inputs.map(Number),r.before,r.size],
      ['交付条件','分装明细','应发件数','应发减原单','已备减应发','复核意见','当前查看'],
      ...Object.keys(conditions).map(k => {
        const row = r[k];
        return [conditions[k].join(' · '),row.packed,row.after,row.delta,row.stagedDelta,
          row.error || (row.remainder !== undefined?`余 ${row.remainder} 件，差 ${row.shortfall} 件凑整`:stockMessage(row)),k===trial.key?'是':''];
      })
    ];
  }
});
