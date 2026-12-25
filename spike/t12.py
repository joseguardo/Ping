"""Sesión nueva real: Ping abre Claude en su terminal, en modo plan y con el primer prompt."""
import json, os, socket, subprocess, tempfile, time
R = os.path.dirname(os.path.dirname(os.path.abspath(__file__))); H = tempfile.mkdtemp(prefix="ping", dir="/tmp"); W = R + "/spike/work"
os.makedirs(H + "/x"); env = {k: v for k, v in os.environ.items() if not k.startswith(("CLAUDE", "AI_AGENT"))}
env.update(PING_HOME=H, PING_CLAUDE_DIR=os.path.expanduser("~/.claude"), PING_CODEX_DIR=H + "/x", PING_TEST="1")
app = subprocess.Popen([R + "/.build/debug/Ping"], env=env, stderr=subprocess.DEVNULL); time.sleep(1.5)
def cmd(t, sid="", **k):
    s = socket.socket(socket.AF_UNIX); s.connect(H + "/ping.sock"); s.sendall((json.dumps({"test": t, "session": sid, **k}) + "\n").encode()); b = b""
    while not b.endswith(b"\n"): b += s.recv(65536)
    return json.loads(json.loads(b)["stdout"])
try:
    print(cmd("start", cwd=W, plan=True, text="Responde solo con la palabra que resulta de unir \"PING\" y 'PONG'. No uses herramientas ni presentes un plan."))
    end = time.time() + 45
    while time.time() < end:
        x = cmd("startterm", cwd=W)
        if "PINGPONG" in x["text"] or "trust" in x["text"].lower(): break
        time.sleep(.5)
    print("PINGPONG" in x["text"], "busy", x["busy"]); print("\n".join(l for l in x["text"].split("\n") if l.strip())[-1800:])
    for i in range(8):
        cmd("sync"); w = [p for p in cmd("projects")["p"] if p["name"] == "work"]; print(i, w)
        for f in os.listdir(os.path.expanduser("~/.claude/sessions")):
            try: j = json.load(open(os.path.expanduser("~/.claude/sessions/") + f))
            except Exception: continue
            if j.get("cwd") == W: print("  registro", f, {k: j.get(k) for k in ("kind", "entrypoint", "status", "sessionId")})
        if w and w[0]["ids"]: print("ir allí:", cmd("open", w[0]["ids"][0])); break
        time.sleep(1)
finally:
    try: cmd("startterm", cwd=W, close=True)
    except Exception: pass
    app.terminate(); app.wait(5)
