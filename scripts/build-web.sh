#!/bin/sh
set -eu
cd "$(dirname "$0")/.."
moon build --target js --release web/bridge
python3 - <<'PY'
import base64, html, json, os
from pathlib import Path
core = Path(os.environ.get('MOON_HOME', Path.home()/'.moon'))/'lib/core'
licenses = '\n'.join(p.read_text() for p in [Path('LICENSE'),core/'LICENSE',core/'NOTICE'])
bundle = Path('_build/js/release/build/web/bridge/bridge.js').read_bytes()
samples = {key: Path('examples/'+key+'.json').read_text()
           for key in ['harbor','harbor-fixed','trust','trust-fixed']}
samples['checkpoint'] = Path('examples/checkpoint.twee').read_text()
samples['rules'] = Path('examples/checkpoint.rules.json').read_text()
page = (Path('web/page.html').read_text()
        .replace('ENGINE_BASE64', base64.b64encode(bundle).decode())
        .replace('/* APP */', Path('web/app.js').read_text())
        .replace('/* STYLE */', Path('web/style.css').read_text())
        .replace('/* SAMPLES */', json.dumps(samples).replace('<', r'\u003c'))
        .replace('<!-- LICENSE -->', html.escape(licenses)))
Path('_build/storycheck.html').write_text(page)
PY
