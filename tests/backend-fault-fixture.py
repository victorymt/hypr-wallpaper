"""Fake interpreter/JSON backend for native transport recovery tests only."""
import json
import os
from pathlib import Path
import sys
import time

if sys.argv[-1] != 'serve':
    executable = os.environ['HYPR_WALLPAPER_TEST_REAL_PYTHON']
    os.execv(executable, [executable, *sys.argv[1:]])

sys.path.insert(0, str(Path(__file__).resolve().parent.parent))
from backend.wallpaper import Library, cache_root

control = Path(os.environ['HYPR_WALLPAPER_TEST_CONTROL'])
with open(os.environ['HYPR_WALLPAPER_TEST_STARTS'], 'a') as output:
    output.write(json.dumps({'pid': os.getpid()}) + '\n')
library = Library(os.environ['HYPR_WALLPAPER_DIR'], cache_root())
print(json.dumps({'ready': True}), flush=True)
for line in sys.stdin:
    request = json.loads(line)
    mode = control.read_text()
    if mode == 'scan-exit' and request['op'] == 'scan':
        sys.exit(7)
    if mode == 'render-exit' and request['op'] == 'render':
        sys.exit(8)
    if mode == 'malformed':
        print('{invalid', flush=True)
        continue
    if mode == 'render-hang' and request['op'] == 'render':
        time.sleep(60)
    try:
        if request['op'] == 'scan':
            result = library.scan()
        else:
            result = library.render(request['path'], request['key'], request['kind'])
        print(json.dumps({'id': request['id'], 'ok': True, **result}), flush=True)
    except Exception as error:
        print(json.dumps({'id': request['id'], 'ok': False, 'error': str(error)}), flush=True)
