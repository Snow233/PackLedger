// Keep both the tolerances and all choices separate from the actual order.
const choiceText = {
  exact:['ok','件数相符'], confirm:['warn','需确认'], outside:['muted','超过上限'],
};
function evaluateChoices(inputs, rows, limits) {
  return JSON.parse(core.alternatives(inputs[0],inputs[1],JSON.stringify(rows),...limits));
}
function exactInputs(inputs, rows, result, index) {
  const version=result.versions?.[index];
  if (!version?.choices.some(c=>c.decision==='exact')) return null;
  return [inputs[0],inputs[1],...rows[index],inputs[4]];
}
function choiceSheet(rows, limits, report) {
  const data=[['原件数','少发上限','多发上限','方案','每盒件数','每箱盒数','每箱件数','整箱数','方案件数','较原单','复核意见']];
  report.versions.forEach((version,i)=>{
    const header=[report.requested,...limits.map(Number),i+1,...rows[i].map(Number),version.size];
    for (const c of version.choices) {
      data.push([...header,c.packs,c.pieces,c.delta,c.decision==='exact'?'件数相符，请确认包装版本':choiceText[c.decision][1]]);
    }
    if (version.overflowGap) data.push([...header,'','','','再加 '+version.overflowGap+' 件超出计数上限']);
  });
  return data;
}
function versionPreview(v,i) {
  const results=v.choices.map(c=>{
    const [tone,label]=choiceText[c.decision];
    const use=c.decision==='exact'?
      `<button class="button primary small" data-use="${i}" aria-label="试算方案 ${i+1}，${fmt(c.packs)} 箱">带回试算${icon('arrow',14)}</button>`:'';
    return `<div class="caseChoice">
      <span>${fmt(c.packs)} 箱 <b>${fmt(c.pieces)} 件</b></span>
      ${c.delta?difference(c.delta):''}${badge(tone,c.decision==='outside'?(c.delta<0?'少发超限':'多发超限'):label)}${use}</div>`;
  });
  if (v.overflowGap) results.push(`<p class="help">再加 ${fmt(v.overflowGap)} 件能装满下一箱，但会超出计数上限。</p>`);
  return results.join('');
}
function compareOptions() {
  const [,,inner,outer]=trial.inputs;
  const example=inner==='5' && outer==='4'?['3','4']:['5','4'];
  const options=trial.options??{rows:[[inner,outer],example],limits:['0','0']};
  const rows=options.rows.map(r=>r.slice()), limits=options.limits.slice();
  if (rows[0][0]!==inner || rows[0][1]!==outer) rows[0]=[inner,outer];
  let report;
  showDialog('比较整箱装法',`<section class="caseChooser">
    <div class="limitLine"><div><span class="help">原单共</span><h3>${fmt(calculation.before)} 件</h3></div>
      ${labelNumber('lessLimit','少发上限',limits[0],'件')}${labelNumber('moreLimit','多发上限',limits[1],'件')}</div>
    <p class="help">方案 1 沿用当前箱规。件数刚好的方案可以带回试算。多发或少发都要先征得客户同意。</p>
    <div id="choiceRows"></div>
    <div id="choiceIssue" role="alert"></div>
    <div class="choiceFoot"><button id="moreChoice" class="quiet blue">${icon('add',15)}添加箱规</button>
      <button id="choiceCsv" class="button small">${icon('save',15)}导出比选表</button></div>
    </section>`,true);
  function paint() {
    checkFields(modal);
    report=evaluateChoices(trial.inputs,rows,limits);
    byId('choiceIssue').innerHTML=report.error?`<p class="importError">${esc(report.error)}</p>`:'';
    byId('choiceCsv').disabled=Boolean(report.error);
    byId('moreChoice').disabled=rows.length>=6;
    rows.forEach((row,i)=>{
      const v=report.versions?.[i];
      byId('caseSize'+i).textContent=v?fmt(v.size)+' 件 / 箱':'—';
      byId('suggest'+i).innerHTML=v?versionPreview(v,i):'';
    });
    if(report.error) return;
    trial.options={rows:rows.map(r=>r.slice()),limits:limits.slice()};
    modal.querySelectorAll('[data-use]').forEach(button=>button.onclick=()=>{
      const index=Number(button.dataset.use);
      const values=exactInputs(trial.inputs,rows,report,index);
      if(!values) return;
      // Put the newly selected spec first and retain the previous one as a choice.
      [rows[0],rows[index]]=[rows[index],rows[0]];
      trial.options={rows,limits};
      trial.inputs=values;
      trial.key='whole';
      modal.close();
      choose('conversion');
      tell('已按所选箱规重算。创建底稿前请确认包装版本。');
    });
  }
  function mountRows() {
    byId('choiceRows').innerHTML=rows.map(([a,b],i)=>`<article class="optionSlot">
      <div class="slotTitle"><b>方案 ${i+1}</b><span id="caseSize${i}"></span>
      ${i?`<button aria-label="移除方案 ${i+1}" class="quiet" data-remove="${i}">${icon('trash',15)}</button>`:'<small>当前</small>'}</div>
      <div class="slotBody"><div class="pair">
        ${labelNumber('factorA'+i,'每盒件数',a,'件',1)}
        ${labelNumber('factorB'+i,'每箱盒数',b,'盒',1)}
      </div><div id="suggest${i}" class="suggestions"></div></div></article>`).join('');
    rows.forEach((row,i)=>['factorA','factorB'].forEach((name,j)=>{
      const input=byId(name+i);
      input.setAttribute('aria-label','方案 '+(i+1)+(j?' 每箱盒数':' 每盒件数'));
      input.readOnly=i===0;
      input.oninput=()=>{row[j]=input.value; paint()};
    }));
    modal.querySelectorAll('[data-remove]').forEach(button=>button.onclick=()=>{
      rows.splice(Number(button.dataset.remove),1);
      mountRows();
      byId('moreChoice').focus({preventScroll:true});
    });
    paint();
  }
  bind('moreChoice',()=>{
    if(rows.length>=6) return;
    rows.push(['','']);
    mountRows();
    byId('factorA'+(rows.length-1)).focus();
  });
  bind('choiceCsv',()=>{
    if (!report.error) previewFile('PackLedger-整箱比选.csv',csv(choiceSheet(rows,limits,report)),'text/csv',compareOptions);
  });
  ['lessLimit','moreLimit'].forEach((key,i)=>{
    byId(key).oninput=()=>{limits[i]=byId(key).value;paint()};
  });
  mountRows();
}
