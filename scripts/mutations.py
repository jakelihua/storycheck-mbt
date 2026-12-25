"""Check the test suite on controlled faults in isolated, temporary source copies."""
import shutil
import subprocess
import tempfile
from pathlib import Path

root = Path(__file__).resolve().parents[1]
cases = [
    ('search', 'values[k] }))', 'values[k] * 0 }))', 'merge inventories'),
    ('model', '">=" => x >= n', '">=" => x > n', 'strict threshold'),
    ('search', 'positions.length() >= limit', 'positions.length() > limit', 'off-by-one budget'),
    ('replay', 's.node != t.node', 's.node == t.node', 'inverted replay assertion'),
]
with tempfile.TemporaryDirectory(dir=root/'_build') as work:
    work = Path(work)
    shutil.copy(root/'moon.mod',work)
    shutil.copytree(root/'engine',work/'engine')
    subprocess.run(['moon','test'],cwd=work,check=True)
    for file,old,new,label in cases:
        path = work/'engine'/(file+'.mbt')
        original = path.read_text()
        assert original.count(old)==1, old
        path.write_text(original.replace(old,new))
        subprocess.run(['moon','check'],cwd=work,check=True)
        run = subprocess.run(['moon','test'],cwd=work,capture_output=True,text=True)
        path.write_text(original)
        output = run.stdout+run.stderr
        if run.returncode==0 or 'failed:' not in output:
            raise RuntimeError(label+' did not produce a test failure\n'+output)
        print(label, next(x for x in output.splitlines() if 'failed:' in x))
