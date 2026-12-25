"""Claude real + dist/Ping.app, aislado con PING_HOME."""
import socket, tempfile
from claude_drive import *
H = tempfile.mkdtemp(prefix="ping", dir="/tmp"); ROOT = os.path.dirname(D); os.makedirs(H + "/c/sessions"); os.makedirs(H + "/x")
os.environ.update(PING_HOME=H, PING_CLAUDE_DIR=H + "/c", PING_CODEX_DIR=H + "/x", PING_TEST="1")
hk = ROOT + "/dist/Ping.app/Contents/Helpers/ping-hook"; e = lambda **k: [{"hooks": [{"type": "command", "command": f'"{hk}" claude', **k}]}]
W2 = H + "/work"; os.makedirs(W2 + "/.claude")
json.dump({"hooks": {**{n: e() for n in ["SessionEnd", "UserPromptSubmit", "StopFailure", "PostToolUse"]}, "PermissionRequest": e(timeout=3600), "Stop": e(asyncRewake=True, timeout=86400), "SessionStart": e(asyncRewake=True, timeout=86400)}}, open(W2 + "/.claude/settings.json", "w"))
import claude_drive; claude_drive.W = W2
A = subprocess.Popen([ROOT + "/dist/Ping.app/Contents/MacOS/Ping"]); time.sleep(1.5)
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
c = claude_drive.C("real")
try:
    SID = "?"; c.say("Reply with only: hi"); c.until(isres, 30); SID = [m for m in c.msgs if m.get("session_id")][0]["session_id"]
    print("done", till(lambda x: x["st"] == "done"))
    k = len(c.msgs); cmd("send", text="Run exactly this bash command and nothing else: touch from_ping.txt")
    print("wait", till(lambda x: x["st"] == "wait")); cmd("allow"); print("done", till(lambda x: x["st"] == "done")); print("file", os.path.exists(W2 + "/from_ping.txt"))
    c.p.kill(); c = claude_drive.C("real2"); time.sleep(4)   # sesión recién abierta, sin escribir nada
    A2 = [m for m in c.msgs if m.get("session_id")]; print("new session msgs", len(A2)); 
    if A2:
        SID = A2[0]["session_id"]; print(cmd("send", text="Reply with only the word PINGPONG")); print("fresh session woke:", till(lambda x: x["st"] == "done" and "PINGPONG" in x["last"], 15))
finally: c.p.kill(); A.kill()
