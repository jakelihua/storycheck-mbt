// Measure the same release JS bridge used offline. Parsing and report encoding
// are timed, JS verification and console I/O are outside the timed interval.
import {analyze} from '../_build/js/release/build/web/bridge/bridge.js';
import assert from 'node:assert/strict';
import {performance} from 'node:perf_hooks';
import {cpus} from 'node:os';
console.log(process.version,process.platform,process.arch,cpus()[0].model);
for (const size of [100,1000,10000]) {
  const raw=JSON.stringify({start:'hub',variables:{x:[0,0,size-2]},
    nodes:{hub:[{id:'next',to:'hub',add:{x:1}},{id:'finish',to:'end',when:[['x','==',size-2]]}],end:[]},
    endings:['end']});
  const times=[];
  for(let i=-3;i<15;i++) {
    const start=performance.now();
    const data=analyze('--states',raw,size,'');
    const ms=performance.now()-start;
    const r=JSON.parse(data);
    assert.equal(r.status,'OK');
    assert.equal(r.states.length,size);
    assert.equal(r.transitions,size);
    if(i>=0) times.push(ms);
  }
  times.sort((a,b)=>a-b);
  console.log(size,'states · ms min/median/max', ...[times[0],times[7],times[14]].map(x=>x.toFixed(2)));
  assert.equal(JSON.parse(analyze('--states',raw,size-1,'')).status,'UNKNOWN');
}
// One live counter plus 999 disabled choices: force the separate inspection cap.
const edges=[{id:'next',to:'a',add:{x:1}}];
for(let i=0;i<999;i++) edges.push({id:String(i),to:'a',when:[['x','<',0]]});
const raw=JSON.stringify({start:'a',variables:{x:[0,0,2000]},nodes:{a:edges},endings:[]});
const cut=JSON.parse(analyze('--states',raw,10000,''));
assert.equal(cut.status,'UNKNOWN');
assert.equal(cut.reason,'CHOICE_LIMIT');
assert.equal(cut.states.length,1001);
assert.equal(cut.trapped,0);
console.log('Choice budget cutoff verified');
