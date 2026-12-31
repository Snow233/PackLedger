const dispatchInitial = ['20','10','3','4','7','5'];
let dispatchState = {inputs:dispatchInitial.slice(),voidSecond:'no'};
let dispatchResult;
function renderDispatch(){
  dispatchState.inputs = ['order','oldSize','innerSize','caseSize','firstBatch','secondBatch'].map(id=>byId(id).value);
  dispatchState.voidSecond = byId('voidSecond').value;
  checkFields(work);
  dispatchResult = JSON.parse(core.dispatch(...dispatchState.inputs,dispatchState.voidSecond));
  const r = dispatchResult;
  validate(!r.error);
  if(r.error){byId('result').innerHTML=problemPanel(r.error);return}
  const settled = r.remaining===0 && r.excess===0;
  const tone = settled?'ok':r.excess?'stop':'warn';
  const status = settled?badge('ok','已按计划发足'):r.excess?badge('stop','超发 '+fmt(r.excess)+' 件'):badge('warn','还欠 '+fmt(r.remaining)+' 件');
  const note = r.excess?'请停止后续出库，超出的数量不能抵销其他商品。':r.remaining?'可按新单号补发，已记录的单号不要复用。':'事件日志与应发量一致。';
  byId('result').innerHTML=`<div class="dispatchHero">
    <div class="dispatchMetric"><span>应发量</span><b>${fmt(r.expected)} <small>件</small></b></div>
    <div class="dispatchMetric"><span>有效已发</span><b>${fmt(r.sent)} <small>件</small></b></div>
    <div class="dispatchMetric"><span>待处理</span><b class="${tone}">${fmt(r.remaining||r.excess)} <small>件</small></b></div>
    <div class="dispatchStatus">${status}<p>${note}</p></div>
  </div>
  <section class="panel logPanel"><div class="panelHead"><h2>事件回放</h2><span class="mutedText">按单号幂等 · 可整笔冲销</span></div>
    <div class="eventList"><div><i class="eventDot good"></i><span><b>dispatch-1</b><small>首批发出 ${esc(dispatchState.inputs[4])} 箱</small></span><em>有效</em></div>
    <div><i class="eventDot ${r.voided.includes('dispatch-2')?'warn':'good'}"></i><span><b>dispatch-2</b><small>次批发出 ${esc(dispatchState.inputs[5])} 箱</small></span><em>${r.voided.includes('dispatch-2')?'已冲销':'有效'}</em></div></div>
    <div class="logFoot">${icon('info',16)}<span>有效单号 ${r.active.length} 个，冲销单号 ${r.voided.length} 个。重复重试不会重复计量。</span></div></section>`;
}
pages.set('dispatch',{
  title:'出库复核',icon:'truck',subtitle:'回放分批出库日志，识别欠发、超发和整笔冲销。',
  mount(){
    const [order,old,inner,outer,first,second]=dispatchState.inputs;
    work.innerHTML=`<div class="columns">
      <section class="panel inputs">
        <div class="panelHead"><h2>出库参数</h2>${resetButton('恢复分批发货样单')}</div>
        <div class="fieldGroup"><h3>${icon('docs',17)}订单箱规</h3>
          <div class="pair">${labelNumber('order','订单箱数',order,'箱')}${labelNumber('oldSize','原每箱件数',old,'件',1)}</div>
          <div class="pair">${labelNumber('innerSize','每盒件数',inner,'件',1)}${labelNumber('caseSize','每箱盒数',outer,'盒',1)}</div>
        </div>
        <div class="fieldGroup"><h3>${icon('truck',17)}两批出库</h3>
          ${labelNumber('firstBatch','首批发出',first,'箱')}
          ${labelNumber('secondBatch','次批发出',second,'箱')}
          <label class="field"><span>次批事件</span><select id="voidSecond"><option value="no" ${dispatchState.voidSecond==='no'?'selected':''}>正常保留</option><option value="yes" ${dispatchState.voidSecond==='yes'?'selected':''}>整笔冲销</option></select></label>
          <p class="help">每批使用固定单号。冲销会撤回整笔次批，后续修正应创建新单号。</p>
        </div>
      </section><div id="result" class="result"></div></div>`;
    bind('reset',()=>{dispatchState={inputs:dispatchInitial.slice(),voidSecond:'no'};choose('dispatch')});
    ['order','oldSize','innerSize','caseSize','firstBatch','secondBatch'].forEach(id=>byId(id).addEventListener('input',renderDispatch));
    byId('voidSecond').addEventListener('change',renderDispatch);
    renderDispatch();
  },
  report(){
    const r=dispatchResult;if(r?.error)return;
    return [['订单箱数','原每箱件数','每盒件数','每箱盒数','首批箱数','次批箱数','次批事件','应发件数','有效已发','待处理'],
      [...dispatchState.inputs,dispatchState.voidSecond,r.expected,r.sent,r.remaining||r.excess]];
  }
});
