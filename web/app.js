const $ = id => document.getElementById(id);
function el(tag, content, cls = '') {
  const x = document.createElement(tag);
  x.textContent = content;
  x.className = cls;
  return x;
}
const lost = s => ['NO_EXIT', 'DEAD_END'].includes(s.outcome);
const labels = {SAFE:'可通关', ENDING:'合法结局', DEAD_END:'无可选操作', NO_EXIT:'无法通关', UNKNOWN:'未知'};
let projection, r, story, groups, selected, baseline, suite, raw, limit, fixed, custom, inspected;
const call = (mode, tests = '') => JSON.parse(analyze(mode, raw, limit, tests));
function invalidate(message = '') {
  $('error').textContent = message;
  $('error').hidden = !message;
  $('output').hidden = true;
}
function run(reset = false) {
  invalidate();
  if (reset) { baseline=null; suite=null; }
  projection=null;
  raw = $('source').value;
  limit = Number($('limit').value);
  if (!Number.isInteger(limit) || limit < 1 || limit > 100000) return invalidate('状态上限必须为 1 到 100000 之间的整数。');
  try {
    const twee=$('format').value==='twee';
    $('projection').hidden=!twee;
    if(twee) {
      projection=call('--twee',$('rules').value.trim()||'{}');
      if(projection.status==='INVALID') return invalidate(projection.error);
      if(projection.notices.includes('NO_DECLARED_ENDINGS')) {
        const leaves=projection.leaves.slice(0,10).join('、')||'无';
        return invalidate('尚未指定结局。请在结局段落标题后加 [ending]，或填写 endings 数组。无出边的候选段落（最多 10 个）为 '+leaves);
      }
      raw=JSON.stringify(projection.model);
      $('boundary').textContent='仅检查静态链接和附加规则，不运行原作'+(projection.notices.includes('HTML_NOT_EVALUATED')?'。HTML 未执行。':'。');
    }
    r = call('--states');
    if (r.status === 'INVALID') return invalidate(r.error);
    story = JSON.parse(raw);
    groups = new Map(Object.keys(story.nodes).map(name => [name, []]));
    r.states.forEach((s,i) => groups.get(s.node).push(i));

    if (!suite && r.status !== 'UNKNOWN') {
      suite = call('--generate');
      baseline = r.trapped;
    }
    const unknown = r.status === 'UNKNOWN', ok = r.status === 'OK';
    const banner = $('overview'), summary = el('div','');
    banner.className = 'row ' + (unknown ? 'unknown' : ok ? '' : 'bad');
    const compare = baseline !== null && !unknown && (fixed || custom);
    const title = unknown ? '结果未知 · 探索未完成' : ok ? '所有可达状态均可通关' :
      r.trapped ? '发现 ' + r.trapped + ' 个受困状态' : '存在未到达的节点';
    const detail = unknown ? r.reason + ' · 未对死路和不可达节点作结论' :
      (compare ? '受困状态 ' + baseline + ' → ' + r.trapped + '　' : '') +
      (r.unseen.length ? '未到达 ' + r.unseen.slice(0,6).join('、') + (r.unseen.length>6?'…':'') :
      r.trapped ? '最短反例只需 ' + (r.witness.length-1) + ' 步，点击节点查看不同走法。' : '所有节点均可到达。');
    summary.append(el('strong',title),el('span',detail));
    const metrics = el('div','','row right');
    for(const [label,value] of [['剧情节点',groups.size],['已发现状态',r.states.length],['有效转移',r.transitions]]) {
      const m = el('div','','metric');
      m.append(el('b',value),label);
      metrics.append(m);
    }
    banner.replaceChildren(summary,metrics);
    $('output').hidden = false;
    $('suite').textContent = suite ? '保留首次完整检查的 ' + suite.checks.length + ' 个检查点，验证路线和通关能力。' : '探索未完成，无法生成测试。';
    $('save').disabled = !suite;
    $("renew").disabled = unknown;
    $('replay').disabled = !suite || unknown;
    $('result').replaceChildren();
    draw();
    focusState(r.witness.at(-1) ?? r.states.findIndex(s=>s.outcome==='ENDING'));
  } catch (e) { invalidate(String(e)); }
}
function route(i) {
  const ids = [];
  while (i >= 0) { ids.push(i); i = r.states[i].parent; }
  return ids.reverse();
}
function focusState(i, name) {
  if (i < 0 && name === undefined) i = 0;
  selected = i;
  const s = r.states[i], node = s?.node ?? name;
  inspected=node;
  const list=$('canvas').querySelector('select');
  if(list) list.value=node;
  for (const b of $('canvas').querySelectorAll('button')) {
    b.classList.toggle('active', b.title === node);
    if (b.title === node) {
      const view = $('scroll');
      view.scrollLeft = b.offsetLeft - (view.clientWidth-b.offsetWidth)/2;
      view.scrollTop = b.offsetTop - (view.clientHeight-b.offsetHeight)/2;
    }
  }
  const panel = $('inspect'), row = el('div','','row');
  row.append(el('h2',node),el('span',s ? labels[s.outcome] : '未到达','right pill ' + (s && lost(s) ? 'bad' : !s || s.outcome==='UNKNOWN' ? 'unknown' : '')));
  panel.replaceChildren(row);
  if(projection) {
    const refs=el('div','','row refs');
    function lineButton(label,line) {
      const button=el('button',label+' · 第 '+line+' 行');
      button.onclick=()=>{
        showEditor(true);
        const src=$('source'), lines=src.value.split('\n');
        const start=lines.slice(0,line-1).reduce((n,t)=>n+t.length+1,0);
        src.focus();
        src.setSelectionRange(start,start+lines[line-1].length);
        src.scrollLeft=0;
        src.scrollTop=Math.max(0,(line-3)*parseFloat(getComputedStyle(src).lineHeight));
      };
      refs.append(button);
    }
    lineButton('段落',projection.lines[node]);
    if(s && s.parent>=0) {
      const prev=r.states[s.parent].node;
      const link=projection.links.find(l=>l.passage===prev && l.id===s.via);
      if(link) lineButton('来路',link.line);
    }
    if(s?.blocked.length) {
      const outgoing=projection.links.filter(l=>l.passage===node);
      const lines=new Set(outgoing.map(l=>l.line));
      for(const n of [...lines].slice(0,5)) lineButton('出路',n);
    }
    panel.append(refs);
  }
  if (!s) { panel.append(el('p',r.status==='UNKNOWN'?'尚未发现该节点。':'检查指向这里的选项和条件。')); return; }
  const picker = el('select','');
  picker.setAttribute('aria-label','选择到达状态');
  const ids = groups.get(node);
  const start = Math.floor(ids.indexOf(i)/100)*100;
  for (const j of ids.slice(start,start+100)) {
    const t = r.states[j];
    picker.add(new Option('#'+j+' · '+(t.via||'入口')+' · '+labels[t.outcome],j,false,j===i));
  }
  picker.onchange = () => focusState(+picker.value);
  panel.append(picker);
  if(ids.length>100) {
    const page = el('div','','row');
    for(const [text,j] of [['上一页',start-100],['下一页',start+100]]) {
      const b = el('button',text);
      b.disabled = !ids[j] && ids[j]!==0;
      b.onclick = ()=>focusState(ids[j]);
      page.append(b);
    }
    panel.append(page);
  }
  const values = el('div','','values');
  for(const [k,v] of Object.entries(s.values)) values.append(el('span',k+' = '+v));
  panel.append(values);
  for(const message of s.blocked) panel.append(el('p',message.replace(' (requires ','（需要 ').replace(/\)$/,'）'), 'bad'));
  function showPath(title, path) {
    panel.append(el('h3',title));
    const line = el('div','','path');
    path.forEach(([action,j],n)=>{
      if(path.length>40 && n>=18 && n<path.length-18) { if(n===18) line.append('…'); return; }
      if(n) line.append(el('span','— '+action+' →'));
      const b = el('button',r.states[j].node);
      b.onclick = () => focusState(j);
      line.append(b);
    });
    panel.append(line);
  }
  const p = route(selected);
  showPath((i===r.witness.at(-1)?'最短反例':'最短到达路径')+' · '+(p.length-1)+' 步',p.map(j=>[r.states[j].via,j]));
  if (i===r.witness.at(-1) && r.continuation.length) {
    const path = [['',i],...r.continuation];
    showPath(new Set(path.map(e=>e[1])).size<path.length?'受困后 · 重复状态':'受困后 · 走入死路',path);
  }
  if(r.witness.length && i!==r.witness.at(-1)) {
    const back = el('button','定位最短反例');
    back.style.marginTop = '16px';
    back.onclick = ()=>focusState(r.witness.at(-1));
    panel.append(back);
  }
}
function draw() {
  const root = $('canvas');
  root.replaceChildren();
  // Layer by static distance from the entry. All safety labels come from the engine.
  const depth = new Map([[story.start,0]]);
  for (const [node,d] of depth) for(const c of story.nodes[node]) if(!depth.has(c.to)) depth.set(c.to,d+1);
  for(const node of groups.keys()) if(!depth.has(node)) depth.set(node,0);
  const columns = [];
  for(const [node,d] of depth) (columns[d]??=[]).push(node);
  $('graphHint').textContent = '点击节点查看状态';
  if(groups.size>250 || Object.values(story.nodes).reduce((n,a)=>n+a.length,0)>800) {
    $('graphHint').textContent = '大图使用节点列表';
    root.style.cssText='width:100%;padding:16px';
    const list=el('select','');
    list.style.width='100%';
    for(const [node,ids] of groups) list.add(new Option(node+' · '+ids.length+' 个状态',node));
    list.onchange=()=>choose(list.value);
    root.append(list);
    return;
  }
  const narrow = $('scroll').clientWidth<560;
  const largest = Math.max(...columns.map(c=>c.length));
  const width = narrow ? Math.max(336,largest*168) : Math.max(3,columns.length)*230;
  const height = narrow ? Math.max(300,columns.length*132+48) : Math.max(320,largest*144+32);
  const coords = new Map();
  columns.forEach((col,d)=>col.forEach((node,i)=>coords.set(node,narrow ?
    [(i+.5)*width/col.length,48+(d+.5)*(height-48)/columns.length] :
    [(d+.5)*width/columns.length,(i+.5)*height/col.length])));
  root.style.cssText='width:'+width+'px;height:'+height+'px';
  const ns='http://www.w3.org/2000/svg';
  function svg(tag,attrs,parent) {
    const x = document.createElementNS(ns,tag);
    for(const [k,v] of Object.entries(attrs)) x.setAttribute(k,v);
    parent.append(x);
    return x;
  }
  const layer = svg('svg',{width,height,'aria-hidden':true},root);
  for(const [id,color] of [['line','#90a7a0'],['hot','#bf4c35']]) {
    const marker=svg('marker',{id,markerWidth:6,markerHeight:6,refX:5,refY:3,orient:'auto'},layer);
    svg('path',{d:'M0 0L6 3L0 6Z',fill:color},marker);
  }
  const edgeKey=(a,b)=>JSON.stringify([a,b]);
  const path=new Set(), after=new Set();
  let prev;
  for(const j of r.witness) {
    const node=r.states[j].node;
    if(prev) path.add(edgeKey(prev,node));
    prev=node;
  }
  for(const [,j] of r.continuation) {
    const node=r.states[j].node;
    after.add(edgeKey(prev,node));
    prev=node;
  }
  for(const [a,[x,y]] of coords) {
    for(const b of new Set(story.nodes[a].map(c=>c.to))) {
      const [u,v]=coords.get(b), key=edgeKey(a,b);
      const hot=path.has(key)||after.has(key), back=story.nodes[b].some(c=>c.to===a);
      const k=back?14:0, sign=Math.sign(u-x), dir=Math.sign(v-y);
      let d;
      if(a===b) d='M'+(x-24)+' '+(y-39)+'c-36 -56 84 -56 48 -4';
      else if(narrow && y!==v) {
        const mid=(y+v)/2;
        d='M'+(x+k*dir)+' '+(y+dir*39)+'C'+(x+k*dir)+' '+mid+' '+(u+k*dir)+' '+mid+' '+(u+k*dir)+' '+(v-dir*45);
      }
      else if(x===u) d='M'+(x+k*dir)+' '+(y+dir*39)+'L'+(u+k*dir)+' '+(v-dir*45);
      else if(Math.abs(u-x)>240 && columns.length>=3 && Math.abs(depth.get(a)-depth.get(b))>1) {
        d='M'+x+' '+(y-39)+'Q'+((x+u)/2)+' -45 '+u+' '+(v-45);
      } else {
        const mid=(x+u)/2;
        d='M'+(x+sign*69)+' '+(y+k*sign)+'C'+mid+' '+(y+k*sign)+' '+mid+' '+(v+k*sign)+' '+(u-sign*76)+' '+(v+k*sign);
      }
      svg('path',{d,fill:'none',stroke:hot?'#bf4c35':'#90a7a0','stroke-width':hot?2.6:1.8,
        'stroke-dasharray':after.has(key)?'6 4':'none','marker-end':hot?'url(#hot)':'url(#line)'},layer);
    }
  }
  for(const [name,[x,y]] of coords) {
    const ids=groups.get(name), bad=ids.filter(i=>lost(r.states[i])).length;
    const dim=!ids.length || r.status==='UNKNOWN';
    const b=el('button','','node '+(dim?'dim':bad?'lost':''));
    const tag=name===story.start?'入口 · ':story.endings.includes(name)?'结局 · ':'';
    b.style.left=(x-68)+'px'; b.style.top=(y-38)+'px'; b.title=name;
    b.append(el('b',name),el('small',tag+(bad?bad+' / '+ids.length+' 受困':ids.length+' 个状态')));
    b.onclick=()=>choose(name);
    root.append(b);
  }
}
function choose(name) {
  const ids=groups.get(name);
  focusState(ids.find(i=>lost(r.states[i]))??ids[0]??-1,name);
}
function loadSample(repair=false) {
  fixed=repair;
  custom=false;
  const twee=$('preset').value==='checkpoint';
  setFormat(twee?'twee':'json');
  $('rules').value='';
  if(twee) {
    $('source').value=samples.checkpoint;
    const config=JSON.parse(samples.rules);
    if(fixed) config.rules.push({from:'站厅',id:'抄近路',to:'闸机',set:{'车票':1}});
    $('rules').value=fixed?JSON.stringify(config,null,2):samples.rules;
  } else $('source').value=samples[$('preset').value+(fixed?'-fixed':'')];
  $('repair').textContent=fixed?'还原原版':'应用样例修复';
  $('repair').disabled=false;
  $('source').scrollTop=$('source').scrollLeft=0;
  $('limit').value=10000;
  run(!fixed);
}
$('preset').onchange=()=>loadSample();
$('repair').onclick=()=>loadSample(!fixed);
$('run').onclick=()=>run();
function setFormat(format) {
  $('format').value=format;
  $('ruleBox').hidden=format!=='twee';
  $('fields').classList.toggle('split',format==='twee');
}
function showEditor(visible) {
  $('editor').hidden=!visible;
  $('edit').textContent=visible?'收起编辑器':'编辑 / 导入';
}
function changed() {
  custom=true;
  $('preset').value='custom';
  $('repair').textContent='应用样例修复';
  $('repair').disabled=true;
  invalidate('剧情已修改，请重新检查。');
}
$('edit').onclick=()=>showEditor($('editor').hidden);
$('format').onchange=()=>{ setFormat($('format').value); changed(); };
$('source').oninput=$('rules').oninput=changed;
$('limit').oninput=()=>invalidate('预算已修改，请重新检查。');
$('load').onclick=()=>$('file').click();
$('loadRules').onclick=()=>$('ruleFile').click();
function importFile(id,isRules) {
  $(id).onchange=async()=>{
    const f=$(id).files[0];
    if(!f) return;
    $(id).value='';
    try {
      const text=await f.text();
      if(isRules) {
        if(!text.trim()) return invalidate('规则文件为空。');
        $('rules').value=text;
      } else {
        setFormat(/\.(tw|twee)$/i.test(f.name)?'twee':'json');
        $('source').value=text;
        $('source').scrollTop=$('source').scrollLeft=0;
        $('rules').value='';
      }
      changed();
      run(!isRules);
    } catch(e) { invalidate(String(e)); }
  };
}
importFile('file',false);
importFile('ruleFile',true);
function downloadJSON(data,filename) {
  const a=el('a','');
  a.href=URL.createObjectURL(new Blob([JSON.stringify(data,null,2)],{type:'application/json'}));
  a.download=filename;
  a.click();
  setTimeout(()=>URL.revokeObjectURL(a.href),1000);
}
$('save').onclick=()=>downloadJSON(suite,'storycheck-tests.json');
$('export').onclick=()=>downloadJSON(story,'storycheck-model.json');
$('replay').onclick=()=>{
  const res=call('--replay',JSON.stringify(suite));
  $('result').textContent=res.status==='OK'?'全部通过 · '+res.checked+' 个检查点':
    res.status==='ISSUES'?res.failures.length+' / '+res.checked+' 失败 · '+res.failures.slice(0,6).map(([i,reason])=>'#'+i+' '+suite.checks[i].node+' '+reason).join('，'):res.error||res.status;
};
loadSample();

let lastWidth=$('scroll').clientWidth;
window.addEventListener('resize',()=>{
  if ($('output').hidden || lastWidth===$('scroll').clientWidth) return;
  lastWidth=$('scroll').clientWidth;
  draw();
  focusState(selected,inspected);
});
$('renew').onclick=()=>run(true);
