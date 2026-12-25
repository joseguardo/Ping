"""Claude real + dist/Ping.app, aislado con PING_HOME."""
import shutil, socket, tempfile
from claude_drive import *
H = tempfile.mkdtemp(prefix="ping", dir="/tmp"); ROOT = os.path.dirname(D); os.makedirs(H + "/c/sessions"); os.makedirs(H + "/x")
os.environ.update(PING_HOME=H, PING_CLAUDE_DIR=H + "/c", PING_CODEX_DIR=H + "/x", PING_TEST="1")
hk = ROOT + "/.build/debug/ping-hook"; e = lambda **k: [{"hooks": [{"type": "command", "command": f'"{hk}" claude', **k}]}]
W2 = H + "/work"; os.makedirs(W2 + "/.claude")
json.dump({"hooks": {**{n: e() for n in ["SessionEnd", "UserPromptSubmit", "StopFailure", "PostToolUse"]}, "PermissionRequest": e(timeout=3600), "Stop": e(asyncRewake=True, timeout=86400), "SessionStart": e(asyncRewake=True, timeout=86400)}}, open(W2 + "/.claude/settings.json", "w"))
import claude_drive; claude_drive.W = W2
A = subprocess.Popen([ROOT + "/.build/debug/Ping"]); time.sleep(1.5)
def cmd(t, **k):
    s = socket.socket(socket.AF_UNIX); s.connect(H + "/ping.sock"); s.sendall((json.dumps({"test": t, "session": SID, **k}) + "\n").encode()); b = b""
    while not b.endswith(b"\n"):
        c = s.recv(65536); assert c; b += c
    return json.loads(json.loads(b)["stdout"])
def till(f, n=30):
    t = time.time()
    while time.time() < t + n:
        x = cmd("st")
        if f(x): return x
        time.sleep(.1)
    return "TIMEOUT " + json.dumps(x)
os.makedirs(H + "/files"); shutil.copy("/private/tmp/claude-501/s/250351627422/scratchpad/app/v-files.png", H + "/files/captura-1.png")
c = claude_drive.C("img")
try:
    SID = "?"; c.say("Reply with only: hi"); c.until(isres, 30); SID = [m for m in c.msgs if m.get("session_id")][0]["session_id"]; till(lambda x: x["st"] == "done")
    cmd("send", text="¿Qué nombre de archivo PDF se ve en la imagen y qué pone en grande en la cabecera? Responde en una línea.", files=[H + "/files/captura-1.png"])
    x = till(lambda x: x["st"] in ("wait", "done"), 35); print(x)
    if x["st"] == "wait": cmd("allow"); print(till(lambda x: x["st"] == "done", 30))
finally: c.p.kill(); A.kill()
