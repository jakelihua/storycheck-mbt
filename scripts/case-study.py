"""Opt-in reproducibility check on CC0 Twee text. No third-party code executed."""
import argparse
import base64
import hashlib
import json
import subprocess
import tempfile
from pathlib import Path

root = Path(__file__).resolve().parents[1]
revision = '9a1820c1030a322924d144225b48ba9969d307c2'
repo = 'lightlogic/twine-stories'
parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument('--api-first',action='store_true',help='Prefer GitHub Contents to the raw CDN')
args = parser.parse_args()
inputs = {
    'LICENSE':'a2010f343487d3f7618affe54f789f5487602331c0a8d03f49e9a7c547cf0499',
    'README.md':'542b09e678998299319b2bd779074c77e246d3d30340cd516e2755e9b06ea750',
    'stories/HistoiresCouloirs/src/story.twee':'14b1e7a05ec98fc86025e218356391a90033eb34a3728599f458d028a097a890',
    'stories/HistoiresCouloirs/src/chap-couloirs.twee':'82ee2a027d126dad5bfb890ec430d7d876fcda70c10008d6c0ecc9d68f991663',
}
subprocess.run(['moon','build','--target','js','--release','web/bridge'],cwd=root,check=True)
with tempfile.TemporaryDirectory(dir=root/'_build') as temp:
    folder = Path(temp)
    def fetch(name, expected):
        # Two transports, one immutable source and the same mandatory digest.
        endpoints = [
            ('raw', f'https://raw.githubusercontent.com/{repo}/{revision}/{name}'),
            ('api', f'https://api.github.com/repos/{repo}/contents/{name}?ref={revision}'),
        ]
        if args.api_first:
            endpoints.reverse()
        for method, url in endpoints:
            result = subprocess.run(['curl','--proto','=https','-fsS','--retry','2',
                                     '--connect-timeout','8','--max-time','25',
                                     '--max-filesize','262144',url],capture_output=True)
            if result.returncode:
                print(f'{name}: {method} download failed (curl {result.returncode})',flush=True)
                continue
            content = result.stdout
            if method == 'api':
                response = json.loads(content)
                if response.get('encoding') != 'base64' or response.get('path') != name:
                    raise ValueError('Unexpected GitHub Contents response: '+name)
                content = base64.b64decode(response['content'])
            if hashlib.sha256(content).hexdigest()!=expected:
                raise ValueError(f'Digest mismatch for {name} via {method}')
            print(f'{name}: verified via {method}',flush=True)
            return content.decode('utf8')
        raise RuntimeError('Neither GitHub endpoint returned '+name)

    license_text, readme, meta, chapter = [fetch(k,v) for k,v in inputs.items()]
    assert 'CC0 1.0 Universal' in readme and 'CC0' in license_text
    source=meta+chapter
    (folder/'rules.json').write_text(json.dumps({'endings':['piece2']}))

    def check(text,expected):
        (folder/'input.twee').write_text(text,encoding='utf8')
        result=subprocess.run(['node',root/'scripts/story-file.mjs','--twee-check',
                               'input.twee','rules.json'],cwd=folder,text=True,capture_output=True)
        assert result.returncode==expected, result.stderr or 'Unexpected exit status'
        return json.loads(result.stdout)

    original=check(source,0)
    p=original['projection']
    r=original['report']
    assert p['leaves']==['piece2'] and len(p['links'])==4
    assert set(p['lines'])=={'Start','gauche','droite','piece2'}
    assert r['trapped']==0 and not r['unseen'] and r['transitions']==4
    assert r['states'][-1]['outcome']=='ENDING' and len(r['states'])==4
    print('CC0 source verified:',revision,'· 4 nodes, 4 links, 1 declared ending, 0 traps')
    # Perturb one target in memory. Never ship the text, its assets or the changed story.
    link=next(x for x in p['links'] if x['passage']=='gauche')
    def redirect(target):
        rows=source.splitlines(keepends=True)
        i=link['line']-1
        assert rows[i].count('->piece2]]')==1
        rows[i]=rows[i].replace('->piece2]]','->'+target+']]')
        return ''.join(rows)

    broken=check(redirect('missing'),2)
    assert 'line '+str(link['line'])+': broken link' in broken['error']
    loop=check(redirect('gauche'),1)['report']
    assert loop['trapped']==1 and not loop['unseen']
    assert len(loop['witness'])==2 and loop['continuation'][0][1]==loop['witness'][-1]
    assert loop['states'][loop['witness'][-1]]['node']=='gauche'
    print('Injected controls only: broken link at line',link['line'],'· loop detected in one step')
