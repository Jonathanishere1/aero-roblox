"""Talk to Roblox Studio's built-in helper.  studio.py list | studio.py call <tool> '<json>' [more pairs] | studio.py run <file.luau>"""
import base64, json, os, queue, subprocess, sys, threading, time
P = subprocess.Popen(['/Applications/RobloxStudio.app/Contents/MacOS/StudioMCP'], stdin=subprocess.PIPE, stdout=subprocess.PIPE, stderr=subprocess.DEVNULL, text=True)
Q = queue.Queue(); threading.Thread(target=lambda: [Q.put(l) for l in P.stdout], daemon=True).start()
N = 0
def send(o): P.stdin.write(json.dumps(o) + '\n'); P.stdin.flush()
def ask(method, params, wait=float(os.environ.get('WAIT', 45))):
    global N; N += 1; send(dict(jsonrpc='2.0', id=N, method=method, params=params)); end = time.time() + wait
    while time.time() < end:
        try: m = json.loads(Q.get(timeout=max(.05, end - time.time())))
        except queue.Empty: break
        if m.get('id') == N: return m.get('result', m)
    return dict(error=f'no answer in {wait}s')
def show(r, tag='shot'):
    for i, c in enumerate(r.get('content', [])):
        if c['type'] == 'text': print(c['text'])
        elif c['type'] == 'image':
            f = f'{OUT}/{tag}{i}.' + ('png' if 'png' in c.get('mimeType', '') else 'jpg'); open(f, 'wb').write(base64.b64decode(c['data'])); print('image', f)
        else: print(str(c)[:500])
    if 'content' not in r: print(json.dumps(r)[:4000])
OUT = os.environ.get('OUT', 'build/shots'); os.makedirs(OUT, exist_ok=True)
ask('initialize', dict(protocolVersion='2025-03-26', capabilities={}, clientInfo=dict(name='aero', version='1'))); send(dict(jsonrpc='2.0', method='notifications/initialized'))
def ready(limit=15):
    end = time.time() + limit
    while time.time() < end:
        t = ask('tools/list', {}, 3).get('tools', [])
        if t: return t
        time.sleep(.5)
    return []
a = sys.argv[1:]
try:
    if a[0] == 'list':
        t = ready()
        for q in t: print('##', q['name'], '|', q.get('description', '')[:int(os.environ.get('W', 300))].replace('\n', ' '), '|', json.dumps(q['inputSchema'].get('properties', {}))[:int(os.environ.get('W', 300)) * 2])
    else:
        if not ready(): sys.exit('Studio is not answering. Is a place open?')
        for i in range(1, len(a), 2): show(ask('tools/call', dict(name=a[i], arguments=json.loads(a[i + 1]))), os.environ.get('TAG', 'shot') + str(i // 2))
finally: P.kill()
