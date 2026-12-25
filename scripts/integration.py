"""Exercise two consumers without installing anything into the user's registry."""
import json
import subprocess
import tempfile
from pathlib import Path

root = Path(__file__).resolve().parents[1]
with tempfile.TemporaryDirectory(dir=root/'_build') as temp:
    work = Path(temp)
    app = work/'consumer'
    app.mkdir()
    (app/'moon.mod').write_text('''name = "example/qa"
version = "0.1.0"
import {
  "jakelihua/storycheck@0.2.0",
}
''')
    (app/'moon.pkg').write_text('''import {
  "jakelihua/storycheck/engine",
}
''')
    (app/'demo.mbt').write_text('''///|
pub fn smoke(raw : String) -> Int raise {
  let report = @engine.check(raw, limit=100)
  @engine.generate(report).checks.length()
}
''')
    (app/'demo_wbtest.mbt').write_text('''///|
test "public API across modules" {
  let story =
    #|{"start":"s","variables":{},"nodes":{"s":[]},"endings":["s"]}
  assert_eq(smoke(story), 1)
}
''')
    members = json.dumps([str(app),str(root)])
    (work/'moon.work').write_text('members = '+members+'\n')
    subprocess.run(['moon','test',str(app)],cwd=work,check=True)

    def invoke(code,*args):
        result = subprocess.run(['node',root/'scripts/story-file.mjs',*args],
                                cwd=work,capture_output=True,text=True)
        assert result.returncode == code, result.stderr + result.stdout[:200]
        return json.loads(result.stdout)

    counter = {'start':'a','variables':{'x':[0,0,4999]},'endings':['z'],
               'nodes':{'a':[{'id':'step','to':'a','add':{'x':1}},
                             {'id':'exit','to':'z','when':[['x','==',4999]]}], 'z':[]}}
    (work/'counter.json').write_text(json.dumps(counter))
    cases = invoke(0,'--generate','counter.json')
    suite = work/'suite.json'
    suite.write_text(json.dumps(cases))
    assert suite.stat().st_size>262144
    result = invoke(0,'--replay','counter.json','suite.json')
    assert result == {'status':'OK','checked':5001,'failures':[]}
    assert invoke(1,'--states',root/'examples/harbor.json')['trapped']==2
    assert invoke(2,'--states','missing.json')['status']=='INVALID'
    assert invoke(3,'--generate','counter.json','5000')['status']=='UNKNOWN'
    print('External module and file replay passed:',suite.stat().st_size,'bytes, 5001 checkpoints')
