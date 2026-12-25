// Separate oracle: enumerate the entire Cartesian product (including unreachable
// states), then ask Graphlib for all-pairs distances. No engine traversal reused.
import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
import {spawnSync} from 'node:child_process';
import graphlib from '@dagrejs/graphlib';
import {analyze} from '../_build/js/release/build/web/bridge/bridge.js';

const compare = {
  '==':(a,b)=>a===b, '!=':(a,b)=>a!==b, '>':(a,b)=>a>b,
  '<':(a,b)=>a<b, '>=':(a,b)=>a>=b, '<=':(a,b)=>a<=b
};
function verify(m) {
  const raw=JSON.stringify(m);
  const keys=Object.keys(m.variables);
  const encode=(node,v)=>JSON.stringify([node,...keys.map(k=>v[k])]);
  let domain=[{}], initial={};
  for(const [key,[lo,x,hi]] of Object.entries(m.variables)) {
    initial[key]=x;
    domain=domain.flatMap(d=>Array.from({length:hi-lo+1},(_,i)=>({...d,[key]:lo+i})));
  }
  const g=new graphlib.Graph({multigraph:true}), ends=[];
  for(const [n,edges] of Object.entries(m.nodes)) for(const v of domain) {
    const source=encode(n,v);
    g.setNode(source,n);
    if(m.endings.includes(n)) ends.push(source);
    for(const c of edges) {
      if((c.when||[]).some(([k,op,y])=>!compare[op](v[k],y))) continue;
      const w={...v,...c.set};
      for (const [k,d] of Object.entries(c.add||{})) {
        const [lo,,hi]=m.variables[k];
        w[k]=Math.max(lo,Math.min(v[k]+d,hi));
      }
      g.setEdge(source,encode(c.to,w),1,c.id);
    }
  }
  const all=graphlib.alg.dijkstraAll(g), entry=encode(m.start,initial);
  const distance=k=>all[entry][k].distance;
  const live=g.nodes().filter(k=>isFinite(distance(k)));
  const losing=live.filter(k=>ends.every(e=>!isFinite(all[k][e].distance)));
  const r=JSON.parse(analyze('--states',raw,10000,''));
  const ids=r.states.map(s=>encode(s.node,s.values));
  const unseen=Object.keys(m.nodes).filter(n=>live.every(k=>g.node(k)!==n));
  assert.deepEqual(r.unseen,unseen);
  assert.equal(r.status,losing.length||unseen.length?'ISSUES':'OK');
  assert.deepEqual([...ids].sort(),live.sort());
  assert.equal(r.transitions,live.reduce((a,k)=>a+g.outEdges(k).length,0));
  assert.equal(r.trapped,losing.length);
  const distances=[];
  for(const [i,s] of r.states.entries()) {
    const k=ids[i];
    if(i===0) assert.equal(k,entry);
    else assert(g.hasEdge(ids[s.parent],k,s.via));
    distances[i]=i===0?0:distances[s.parent]+1;
    assert.equal(distances[i],distance(k));
    const label=losing.includes(k)?(g.outEdges(k).length?'NO_EXIT':'DEAD_END'):ends.includes(k)?'ENDING':'SAFE';
    assert.equal(s.outcome,label);
  }
  if(losing.length) {
    assert.equal(r.witness.length-1,Math.min(...losing.map(distance)));
    let last=-1;
    for (const i of r.witness) { assert.equal(r.states[i].parent,last); last=i; }
    assert(losing.includes(ids[last]));
    const seen=new Set();
    for(const [via,j] of r.continuation) {
      assert(g.hasEdge(ids[last],ids[j],via));
      seen.add(last);
      last=j;
    }
    assert(seen.has(last)||!g.outEdges(ids[last]).length);
  } else assert.deepEqual(r.witness,[]);
  const suite=analyze('--generate',raw,10000,'');
  const replay=JSON.parse(analyze('--replay',raw,10000,suite));
  assert.equal(replay.checked,live.length);
  assert.deepEqual(replay.failures.map(([i])=>ids[i]).sort(),losing.sort());
  return r;
}

for(const name of ['harbor','harbor-fixed','trust','trust-fixed']) {
  const m=JSON.parse(readFileSync('examples/'+name+'.json','utf8'));
  const projection={start:m.start,endings:m.endings,nodes:{}};
  for(const [k,edges] of Object.entries(m.nodes)) projection.nodes[k]=edges.map(c=>c.to);
  const old=spawnSync('moon',['run','.','--','--stats',JSON.stringify(projection)],
    {cwd:process.env.STATIC_DIR||'.',encoding:'utf8'});
  assert.equal(old.status,0,old.stderr+old.stdout);
  assert.match(old.stdout,/TRAPPED 0/);
  const r=verify(m);
  assert.equal(r.trapped,name.endsWith('fixed')?0:2);
  console.log(name,old.stdout.split('\n')[0],'=> states',r.states.length,'trapped',r.trapped);
}

let state=0x5eedcafe;
const pick=xs=>xs[Math.floor(random()*xs.length)];
function random() {
  state=(Math.imul(state,1664525)+1013904223)>>>0;
  return state/4294967296;
}
let count=0, trapped=0, failures=0;
for(let i=0;i<512;i++) {
  const m={start:'a',endings:['z'],variables:{x:[-1,0,1],y:[0,0,1]},nodes:{a:[],b:[],c:[],z:[]}};
  for(const n of ['a','b','c']) {
    const degree=pick([0,1,2,2,3,4]);
    for(let j=0;j<degree;j++) {
      const c={id:String(j),to:pick(Object.keys(m.nodes))};
      const guard=()=>[pick(['x','y']),pick(Object.keys(compare)),pick([-1,0,1])];
      c.when=Array.from({length:pick([0,0,1,2])},guard);
      if(random()<.7) c.add={x:pick([-2,-1,1,2])};
      if(random()<.6) c.set={y:pick([0,1])};
      m.nodes[n].push(c);
    }
  }
  try {
    const r=verify(m);
    count+=r.states.length;
    trapped+=r.trapped;
    if(r.trapped) failures++;
  } catch(e) { console.error('case',i,JSON.stringify(m)); throw e; }
}
console.log('512 models matched · reachable',count,'· trapped',trapped,'· models with traps',failures);
