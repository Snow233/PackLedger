// A modal owns its draft. Closing it or failing validation never alters a report.
function openSheets(view,{role, line, fresh=false, seed=null, repeat=false}={}) {
  const def=definition[view], roles=def.roles, previous=getDesk(view);
  const headers=sampleTables(view);
  let active=role??roles[0];
  let draft=seed ? {...seed} : fresh ? Object.fromEntries(roles.map(key=>[key,''])) : {...previous.data};
  let restored=false, fileEdited=false, pending=false, errors=[];
  if(repeat) draft[active]=headingOf(previous.data[active])+'\n';
  const fixed=view==='review'?'订单表':'规格表与账面表';
  const editorNote=repeat?'已固定'+fixed+'，请提交完整的本轮'+roleName(active)+'。':
    fresh?'导入全部表格或恢复已保存的底稿':'仅替换编辑过的表格，其余保留原值';
  const title=repeat?'录入复点':fresh?'导入表格':seed?'从换箱试算创建订单':'编辑核对底稿';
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
    <p class="help" id="roleHelp"></p><div id="sheetErrors" aria-live="polite"></div>
    <div class="editFoot"><span class="help">${icon('lock',14)} 只在本机核算　·　每表最多 4 MiB，10,000 行</span>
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
    input.placeholder='拖入文件，或从表格软件粘贴带表头的数据\n'+headingOf(headers[key]);
    input.value=draft[key];
    input.scrollTop=0;
    input.scrollLeft=0;
    input.setAttribute('aria-label',roleName(key)+'内容');
    byId('roleHelp').textContent=(view==='dispatch' && key==='orders'?'只能有一行订单。':'')+sheetRoles[key][1];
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
    alertBox.innerHTML=`<div class="problemList"><b>请先修正 ${fmt(items.length)} 处输入问题</b>
      ${items.slice(0,12).map((e,i)=>`<button data-issue="${i}">${icon('locate',16)}<b>${roleName(e.source)} · 第 ${e.line} 行 第 ${e.column} 列 ${esc(e.field)}</b><span>${esc(e.message)}</span></button>`).join('')}
      ${items.length>12?'<small>先列出前 12 处，修正后再次核对。</small>':''}</div>`;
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
      if(file.size>(archive?32*1024*1024:fileLimit)) throw Error(archive?'底稿超过 32 MiB。':'表格超过 4 MiB，未替换原内容。');
      const raw=await file.arrayBuffer();
      if(!input.isConnected || !modal.open) return;
      let text;
      try { text=normText(new TextDecoder('utf-8',{fatal:true,ignoreBOM:true}).decode(raw)); }
      catch { throw Error('无法按 UTF-8 打开，请先另存为 UTF-8 CSV。'); }
      if(archive) {
        draft=restoreSource(view,text);
        restored=true;
        active=roles[0];
      } else {
        if(!text) throw Error('文件为空，请至少保留表头。');
        validateSize({[active]:text});
        draft[active]=text;
        fileEdited=true;
      }
      alertBox.innerHTML=`<p class="loaded">${icon('good',15)}已读取${archive?'整份底稿':roleName(active)}，核对并应用后才会替换当前结果。</p>`;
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
    if(e.dataTransfer.files.length!==1) return reject('一次请拖入一张 CSV 或 TSV 表格。');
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
        repeat?'已对比本轮与上轮的复点记录。':'已按新表格重新核对',!fresh && !seed && !restored);
    } catch(error) { reject(error.message); }
  };
  switchTo(active,line);
}
