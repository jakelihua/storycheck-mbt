"""Exercise two consumers without installing anything into the user's registry."""
import json
import subprocess
import tempfile
import zipfile
from pathlib import Path

root = Path(__file__).resolve().parents[1]
with tempfile.TemporaryDirectory(dir=root/'_build') as temp:
    work = Path(temp)
    # Treat the distributable as the dependency. The checkout is not a workspace member.
    subprocess.run(['moon','package'],cwd=root,check=True)
    archive = root/'_build/publish/jakelihua-storycheck-0.3.0.zip'
    lib = work/'library'
    tracked=set(subprocess.check_output(['git','ls-files','-z'],cwd=root).decode().split('\0'))
    with zipfile.ZipFile(archive) as package:
        files = set(package.namelist())
        required = {'moon.mod','moon.pkg','README.md','LICENSE','engine/twee.mbt',
                    'engine/pkg.generated.mbti','examples/checkpoint.twee','web/bridge/moon.pkg'}
        if not required <= files or len(files) != len(package.namelist()):
            raise ValueError('Incomplete or ambiguous module archive')
        for name in files:
            if name not in tracked or Path(name).is_absolute() or '..' in Path(name).parts:
                raise ValueError('Unexpected file in package: '+name)
            if (root/name).read_bytes() != package.read(name):
                raise ValueError('Package differs from source: '+name)
        package.extractall(lib)
        print('Validated package contents:',len(files),'files')
    subprocess.run(['moon','test'],cwd=lib,check=True)
    app = work/'consumer'
    app.mkdir()
    (app/'moon.mod').write_text('''name = "example/qa"
version = "0.1.0"
import {
  "jakelihua/storycheck@0.3.0",
}
''')
    (app/'moon.pkg').write_text('''import {
  "jakelihua/storycheck/engine",
}
''')
    (app/'demo.mbt').write_text('''///|
pub fn smoke(raw : String) -> Int raise {
  let projection = @engine.import_twee(raw)
  let report = @engine.check(projection.model.stringify(), limit=100)
  @engine.generate(report).checks.length()
}
''')
    (app/'demo_wbtest.mbt').write_text('''///|
test "public API across modules" {
  let story =
    #|:: Start
    #|[[finish->Home]]
    #|:: Home [ending]
  assert_eq(smoke(story), 2)
}
''')
    members = json.dumps([str(app),str(lib)])
    (work/'moon.work').write_text('members = '+members+'\n')
    for target in ('wasm-gc','js'):
        subprocess.run(['moon','test',str(app),'--target',target],cwd=work,check=True)

    def invoke(code,*args):
        result = subprocess.run(['node',root/'scripts/story-file.mjs',*args],
                                cwd=work,capture_output=True,text=True)
        assert result.returncode == code, result.stderr + result.stdout[:200]
        return json.loads(result.stdout)

    source = lib/'examples/checkpoint.twee'
    overlay = lib/'examples/checkpoint.rules.json'
    assert invoke(0,'--twee',source)['leaves']==['站台']
    assert invoke(0,'--twee-check',source)['report']['trapped']==0
    assert invoke(1,'--twee-check',source,overlay)['report']['trapped']==1
    (work/'empty.json').write_text('')
    assert invoke(2,'--twee-check',source,'empty.json')['status']=='INVALID'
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
