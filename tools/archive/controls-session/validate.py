from pathlib import Path
import subprocess, os, sys, time, re, json
BASE = Path(__file__).parent
ROOT = BASE / 'diablo-controls'
ENGINE = BASE / 'godot-runtime/Godot_v4.7.2-stable_win64_console.exe'
LOGS = BASE / 'validation'
LOGS.mkdir(exist_ok=True)
tests = sys.argv[1:] or ['smoke']
results = []
for test in tests:
    env = dict(os.environ)
    profile = LOGS / ('profile-' + test + '-' + str(time.time_ns()))
    profile.mkdir()
    env['APPDATA'] = str(profile)
    env['OUTPOST_INPUT_MODE'] = 'touch'
    args = [str(ENGINE), '--headless', '--path', str(ROOT)]
    if test == 'import':
        args += ['--editor', '--import', '--quit']
    else:
        args += ['--script', 'res://tests/' + test + '.gd']
    try:
        run = subprocess.run(args, env=env, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, timeout=120)
        output = run.stdout.decode('utf-8', errors='replace')
        code = run.returncode
    except subprocess.TimeoutExpired as e:
        output = (e.stdout or b'').decode('utf-8', errors='replace') + '\nTIMEOUT'
        code = 124
    (LOGS / (test + '.log')).write_text(output, encoding='utf-8')
    errors = [line for line in output.splitlines() if re.search(r'SCRIPT ERROR|Parse Error|Failed to load script|Invalid call|Invalid access|ERROR: FAIL|FAIL .*:|RESULT|TIMEOUT', line)]
    print(json.dumps(dict(test=test, exit=code, diagnostics=errors[:35])), flush=True)
    results.append(dict(test=test, exit=code, diagnostics=errors))
(LOGS / 'latest-results.json').write_text(json.dumps(results, indent=2), encoding='utf-8')
sys.exit(int(any(r['exit'] or any('ERROR' in s or 'FAIL' in s for s in r['diagnostics']) for r in results)))
