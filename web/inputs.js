// A modal owns its draft. Closing it or failing validation never alters a report.
function openSheets(view,{role, line, fresh=false, seed=null, repeat=false}={}) {
  const def=definition[view], roles=def.roles, previous=getDesk(view);
  const headers=sampleTables(view);
  let active=role??roles[0];
  let draft=seed ? {...seed} : fresh ? Object.fromEntries(roles.map(key=>[key,''])) : {...previous.data};
  let restored=false, fileEdited=false, pending=false, errors=[];
  if(repeat) draft[active]=headingOf(previous.data[active])+'\n';
  const fixed=view==='review'?'订单表':'规格表与账面表';
  const editorNote=repeat?'沿用上轮'+fixed+'。请填这次完整的'+roleName(active)+'，包括没变的行。':
    fresh?'依次填好 '+roles.length+' 张表':'点表名切换，其他表会保留';
  const title=repeat?'录入复点':fresh?'导入表格':seed?(view==='review'?'填写待发清单':'填写出库日志'):'编辑底稿';
  showDialog(title,`<div class="sheetEditor">
    <div class="editorNote"><span>${esc(def.title)} · ${editorNote}</span>
    <button class="quiet blue" id="openDraft" ${repeat?'hidden':''}>${icon('open',16)}载入底稿</button></div>
    <input id="filePicker" type="file" hidden accept=".csv,.tsv,.txt,.json">
    <div class="sheetTabs" role="group" aria-label="编辑表格">${(repeat?[active]:roles).map(key=>`<button data-sheet="${key}">${roleName(key)} <small></small></button>`).join('')}</div>
    <div class="editMeta"><div><button class="button small" id="openFile">${icon('upload',16)}选择文件</button>
      <button id="template" class="quiet blue">插入表头</button><button class="quiet blue" id="getTemplate">下载模板</button></div>
      <span class="metaHint">CSV / TSV · UTF-8</span></div>
    <div class="textGrid" id="dropArea"><pre aria-hidden="true" id="lineGutter"></pre>
      <textarea aria-label="表格内容" id="sheetText" aria-describedby="roleHelp" wrap="off" autocomplete="off" spellcheck="false" autocapitalize="off"></textarea></div>
    <div class="help" id="roleHelp"></div><div id="sheetErrors" aria-live="polite"></div>
    <div class="editFoot"><span class="help">${icon('lock',14)} 本机处理　·　每表限 4 MiB、10,000 行</span>
      <div class="links"><button id="dismiss" class="button">取消</button>
      <button id="applySheets" class="button primary">核对并应用 ${icon('arrow',16)}</button></div></div>
    </div>`,true);
  const input=byId('sheetText'), picker=byId('filePicker'), gutter=byId('lineGutter');
  const alertBox=byId('sheetErrors'), area=byId('dropArea');
  const apply=byId('applySheets'), template=byId('template');
  let asDraft=false;
  const tabs=Array.from(modal.querySelectorAll('[data-sheet]'));
  function updateTabs(){
    for(const t of tabs) {
      const key=t.dataset.sheet;
      t.setAttribute('aria-pressed',String(key===active));
      t.classList.toggle('hasIssue',errors.some(e=>e.source===key));
      t.querySelector('small').textContent=draft[key]?fmt(countTable(draft[key]))+' 行':'未填';
    }
  }
  function paintLines() {
    const n=Math.min(20010,input.value.split('\n').length);
    if(gutter.dataset.size!==String(n)){
      gutter.textContent=Array.from({length:n},(_,i)=>i+1).join('\n');
      gutter.dataset.size=n;
    }
    gutter.scrollTop=input.scrollTop;
    template.hidden=Boolean(input.value);
  }
  function switchTo(key,targetLine){
    if(pending || !roles.includes(key)) return;
    active=key;
    input.placeholder='把文件拖到这里，或连表头一起粘贴\n'+headingOf(headers[key]);
    input.value=draft[key];
    input.scrollTop=0;
    input.scrollLeft=0;
    input.setAttribute('aria-label',roleName(key)+'内容');
    byId('roleHelp').innerHTML=sheetHelp(view,key);
    updateTabs();
    paintLines();
    if(targetLine) {
      const rows=input.value.split('\n');
      const i=Math.max(0,Math.min(rows.length-1,targetLine-1));
      const offset=i?rows.slice(0,i).join('\n').length+1:0;
      input.focus({preventScroll:true});
      input.setSelectionRange(offset,offset+rows[i].length);
      input.scrollTop=Math.max(0,i*24-50);
      gutter.scrollTop=input.scrollTop;
    }
  }
  function clearErrors() {
    errors=[];
    alertBox.replaceChildren();
    input.removeAttribute('aria-invalid');
  }
  function reject(message) {
    alertBox.innerHTML=`<p class="importError" role="alert">${icon('alert',16)}${esc(message)}</p>`;
  }
  function showIssues(items){
    errors=items;
    const first=items[0];
    switchTo(first.source,first.line);
    input.setAttribute('aria-invalid','true');
    alertBox.innerHTML=`<div class="problemList"><b>有 ${fmt(items.length)} 处要改，点下方提示回到原行</b>
      ${items.slice(0,12).map((e,i)=>`<button data-issue="${i}">${icon('locate',16)}<b>${roleName(e.source)} · 第 ${e.line} 行 第 ${e.column} 列 ${esc(e.field)}</b><span>${esc(e.message)}</span></button>`).join('')}
      ${items.length>12?'<small>这里只显示前 12 处。改完后再点「核对并应用」。</small>':''}</div>`;
    alertBox.querySelectorAll('[data-issue]').forEach(el=>el.onclick=()=>{
      const e=items[Number(el.dataset.issue)];
      switchTo(e.source,e.line);
    });
    alertBox.scrollIntoView({block:'nearest'});
  }
  function setBusy(value) {
    pending=value;
    input.readOnly=value;
    for(const el of [...tabs,apply,template,byId('openFile'),byId('openDraft')]) el.disabled=value;
  }
  async function loadFile(file,archive) {
    if(!file || pending) return;
    clearErrors();
    setBusy(true);
    try {
      if(file.size>(archive?32*1024*1024:fileLimit)) throw Error(archive?'底稿大于 32 MiB，无法打开。':'表格大于 4 MiB，原表已保留。');
      const raw=await file.arrayBuffer();
      if(!input.isConnected || !modal.open) return;
      let text;
      try { text=normText(new TextDecoder('utf-8',{fatal:true,ignoreBOM:true}).decode(raw)); }
      catch { throw Error('读不出文件编码。请另存为 UTF-8 后重试。'); }
      if(archive) {
        draft=restoreSource(view,text);
        restored=true;
        active=roles[0];
      } else {
        if(!text) throw Error('文件是空的。还没有数据时也要留一行表头。');
        validateSize({[active]:text});
        draft[active]=text;
        fileEdited=true;
      }
      alertBox.innerHTML=`<p class="loaded">${icon('good',15)}已读取${archive?'整份底稿':roleName(active)}。点「核对并应用」后才会更新报告。</p>`;
    } catch(error) {
      if(input.isConnected && modal.open) reject(error.message);
    } finally {
      if(input.isConnected && modal.open) {
        setBusy(false);
        switchTo(active);
      }
    }
  }
  function fileDialog(archive) {
    asDraft=archive;
    picker.accept=archive?'.json':'.csv,.tsv,.txt';
    picker.value='';
    picker.click();
  }
  picker.onchange=()=>loadFile(picker.files[0],asDraft);
  bind('openFile',()=>fileDialog(false));
  bind('openDraft',()=>fileDialog(true));
  for(const type of ['dragenter','dragover']) area.addEventListener(type,e=>{
    e.preventDefault();area.classList.add('dragging');
  });
  area.ondragleave=()=>area.classList.remove('dragging');
  area.ondrop=e=>{
    e.preventDefault();area.classList.remove('dragging');
    if(e.dataTransfer.files.length!==1) return reject('请一次只拖入一个 CSV 或 TSV 文件。');
    loadFile(e.dataTransfer.files[0],false);
  };
  for(const t of tabs) t.onclick=()=>switchTo(t.dataset.sheet);
  input.oninput=()=>{
    draft[active]=input.value;
    clearErrors();
    updateTabs();
    paintLines();
  };
  input.onscroll=()=>{gutter.scrollTop=input.scrollTop};
  bind('template',()=>{
    if(!input.value) {
      draft[active]=headingOf(headers[active])+'\n';
      clearErrors(); switchTo(active);
      input.focus();
      input.setSelectionRange(input.value.length,input.value.length);
    }
  });
  bind('getTemplate',()=>saveFile(active+'.csv','\ufeff'+headingOf(headers[active])+'\r\n','text/csv;charset=utf-8'));
  bind('dismiss',()=>modal.close());
  apply.onclick=()=>{
    if(pending) return;
    clearErrors();
    try {
      const report=evaluateDesk(view,draft);
      if(report.errors) return showIssues(report.errors);
      const sample=!fresh && !seed && !restored && !fileEdited && previous.sample;
      const origin=restored?'已载入底稿':sample?'已编辑样单':seed?'来自换箱试算':fileEdited?'本地表格':'手工录入';
      installDesk(view,draft,report,origin,sample,
        repeat?'复点完成，点「查看变化」对照两次记录。':'报告已更新。',!fresh && !seed && !restored);
    } catch(error) { reject(error.message); }
  };
  switchTo(active,line);
}
