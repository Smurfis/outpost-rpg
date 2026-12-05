import os
import pathlib
import subprocess
import sys

base = pathlib.Path(r'C:\Users\smurf\Projects\outpost-rpg\.worktrees')
project = base / sys.argv[1]
env = os.environ.copy()
env['APPDATA'] = str(base / ('smoke-profile-' + sys.argv[2]))
pathlib.Path(env['APPDATA']).mkdir(exist_ok=True)
test = sys.argv[3] if len(sys.argv) > 3 else 'smoke'
command = [str(base / 'godot-runtime' / 'Godot_v4.7.2-stable_win64_console.exe'), '--headless', '--path', str(project), '--script', 'res://tests/' + test + '.gd']
log = base / ('smoke-compare-' + sys.argv[2] + '.log')
with log.open('w', encoding='utf-8') as out:
    try:
        result = subprocess.run(command, stdout=out, stderr=subprocess.STDOUT, env=env, timeout=55)
        print('exit code:', result.returncode, 'log:', log)
    except subprocess.TimeoutExpired:
        print('timed out after 55 seconds; log:', log)
