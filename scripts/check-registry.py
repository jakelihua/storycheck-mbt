"""Opt-in public-registry check. No local workspace or publication step."""
import json
import os
from pathlib import Path
import subprocess
import tempfile

module = 'jakelihua/storycheck'
version = '0.3.0'
release = module + '@' + version
checksum = '9287472baaa9c9f300e3887a0fb5563883b8f6bef34e589c01c0a3b94c4ed676'
env = dict(os.environ, MOON_REGISTRY_API='1')

with tempfile.TemporaryDirectory(prefix='storycheck-consumer-') as scratch:
    root = Path(scratch)
    if any((folder/'moon.work').exists() for folder in root.parents):
        raise SystemExit('Use a temporary directory outside a MoonBit workspace')
    def moon(*args):
        return subprocess.run(['moon', *args], cwd=root, env=env, check=True,
                              stdout=subprocess.PIPE, text=True).stdout

    entry = json.loads(moon('view',release,'--json'))['result']
    if (entry['module'] != module or entry['version'] != version or entry['yanked']
            or entry['metadata']['license'] != 'MIT' or entry['metadata']['checksum'] != checksum):
        raise SystemExit('Unexpected registry metadata')
    (root/'moon.mod').write_text('name = "example/storycheck_smoke"\nversion = "0.1.0"\n')
    moon('add',release)
    package = root/'.mooncakes'/module
    if not (package/'engine/pkg.generated.mbti').is_file():
        raise SystemExit('Registry download did not install the public interface')
    (root/'moon.pkg').write_text('import { "jakelihua/storycheck/engine", }\n')
    (root/'smoke.mbt').write_text('''///|
pub fn run_check(text : String, overlay : String) -> @engine.Report raise {
  let graph = @engine.import_twee(text, overlay~)
  @engine.check(graph.model.stringify())
}
''')
    (root/'smoke_wbtest.mbt').write_text('''///|
test "distinguish two inventories arriving at the same door" {
  let text =
    #|:: Start
    #|[[skip->Door]] [[buy->Door]]
    #|:: Door
    #|[[Exit]]
    #|:: Exit [ending]
  let rules =
    #|{"variables":{"ticket":[0,0,1]},"rules":[
    #|{"from":"Start","id":"buy","to":"Door","set":{"ticket":1}},
    #|{"from":"Door","id":"Exit","to":"Exit","when":[["ticket","==",1]]}]}
  assert_eq(run_check(text, "{}").status, "OK")
  let r = run_check(text, rules)
  assert_eq(r.trapped, 1)
  assert_eq(r.witness, [0, 1])
  assert_eq(r.states[1].via, "skip")
  assert_eq(@engine.generate(r).checks.length(), 4)
}
''')
    for target in ('wasm-gc','js'):
        print(target, moon('test','--target',target).strip())
    print('Registry check passed:', release)
