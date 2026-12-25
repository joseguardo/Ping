#!/usr/bin/env python3
"""Ping, la compañera y la extensión de Claude de verdad, en un VS Code aparte. Usa el portapapeles y devuelve su texto."""
import json, os, shutil, socket, subprocess, tempfile, time
HERE = os.path.dirname(os.path.abspath(__file__)); ROOT = os.path.dirname(os.path.dirname(HERE)); T = os.path.realpath(tempfile.mkdtemp(prefix="pingvs", dir="/tmp"))
app = subprocess.run(["osascript", "-e", 'POSIX path of (path to application id "com.microsoft.VSCode")'], capture_output=True, text=True).stdout.strip()
W, U = T + "/prueba", T + "/perfil"; os.makedirs(W); os.makedirs(U + "/User"); os.makedirs(T + "/claude/sessions")
json.dump({"security.workspace.trust.enabled": False, "workbench.startupEditor": "none", "claudeCode.preferredLocation": "panel", "claudeCode.initialPermissionMode": "plan", "claudeCode.newLook": True, "telemetry.telemetryLevel": "off", "update.mode": "none"}, open(U + "/User/settings.json", "w"))
s = socket.socket(); s.bind(("127.0.0.1", 0)); PORT = str(s.getsockname()[1]); s.close()
E = {**{k: v for k, v in os.environ.items() if not k.startswith(("ELECTRON_", "VSCODE_", "CLAUDE"))}, "PING_HOME": T}
def cmd(t, sid="", **k):
    c = socket.socket(socket.AF_UNIX); c.connect(T + "/ping.sock"); c.sendall((json.dumps({"test": t, "session": sid, **k}) + "\n").encode()); return json.loads(json.loads(c.makefile().readline())["stdout"])
def dom(): return json.loads(subprocess.run(["node", HERE + "/dom.js", PORT], capture_output=True, text=True, timeout=10).stdout or "[]")
def mine():
    d = os.path.expanduser("~/.claude/sessions/"); r = []
    for f in os.listdir(d):
        try: j = json.load(open(d + f))
        except Exception: continue
        if j.get("cwd") == W: r.append(j)
    return sorted(r, key=lambda j: j["startedAt"])
def till(f, t):
    e = time.time() + t
    while time.time() < e:
        x = f()
        if x: return x
        time.sleep(.2)
    return f()
old = subprocess.run(["pbpaste"], capture_output=True).stdout
P = subprocess.Popen([ROOT + "/.build/debug/Ping"], env={**E, "PING_TEST": "1", "PING_CLAUDE_DIR": T + "/claude"}, stderr=subprocess.DEVNULL)
V = subprocess.Popen([app + "Contents/MacOS/" + os.listdir(app + "Contents/MacOS")[0], "--user-data-dir", U, "--extensionDevelopmentPath=" + ROOT + "/vscode", "--remote-debugging-port=" + PORT, "--new-window", W], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, env=E)
try:
    print("conecta:", till(lambda: os.path.exists(T + "/ping.sock") and cmd("fits")["mode"], 25))
    cmd("plus", cwd=W); t = time.time(); till(lambda: not cmd("jumps")["opening"], 8); print(f"«+»: confirmado en {time.time() - t:.1f} s"); print("  ", till(lambda: [x for x in dom() if x["focus"] and x["inputs"]], 10)); till(mine, 5)
    cmd("start", cwd=W, text="hola «dos»", plan=True); print("con prompt:", till(lambda: [x["inputs"] for x in dom() if x["focus"] and x["inputs"] == ["hola «dos»"]], 10)); till(lambda: len(mine()) > 1, 5)
    a = mine()[0]; json.dump({**a, "status": "idle"}, open(T + "/claude/sessions/1.json", "w")); cmd("sync")
    subprocess.run(["pbcopy"], input="mensaje ñ".encode(), env={**os.environ, "LC_ALL": "en_US.UTF-8"}); cmd("send", a["sessionId"], text="mensaje ñ"); till(lambda: "Pegado" in cmd("st", a["sessionId"])["notice"], 6); time.sleep(.4)
    print("mensaje a la primera:", cmd("st", a["sessionId"])["notice"], [(x["inputs"], x["focus"]) for x in dom()])
finally:
    V.terminate(); P.kill(); subprocess.run(["pbcopy"], input=old); V.wait(10); time.sleep(1); shutil.rmtree(T, ignore_errors=True)
