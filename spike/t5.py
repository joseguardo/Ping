"""Imita a la extensión de Codex: app-server por stdio."""
from claude_drive import *
R = f"cdx-{int(time.time())}"; CX = sorted(glob.glob(os.path.expanduser("~/.vscode/extensions/openai.chatgpt-*/bin/macos-aarch64/codex")))[-1]
TR = "projects.\"" + os.path.dirname(os.path.dirname(D)) + "\".trust_level=\"trusted\""
c = C.__new__(C); c.run = R; c.msgs = []; c.t0 = time.time()
c.p = subprocess.Popen([CX, "--dangerously-bypass-hook-trust", "-c", TR, "-c", 'model_reasoning_effort="low"', "app-server"], cwd=W, env={**os.environ, "SPIKE_RUN": R}, stdin=-1, stdout=-1, stderr=open(f"{D}/err-{R}.txt", "w"), text=True, bufsize=1)
threading.Thread(target=c.read, daemon=True).start(); N = [0]
def call(m, p, secs=30):
    N[0] += 1; i = N[0]; c.send({"id": i, "method": m, "params": p}); r = c.until(lambda x: x.get("id") == i and "method" not in x, secs); return (r or {}).get("result") or r
turns = lambda: [m for m in c.msgs if m.get("method") == "turn/completed"]
try:
    call("initialize", {"clientInfo": {"name": "ping_spike", "title": "Ping spike", "version": "0"}, "capabilities": {"experimentalApi": True}}); c.send({"method": "initialized"})
    print("HOOKS", json.dumps(call("hooks/list", {"cwds": [W]}))[:900])
    th = call("thread/start", {"cwd": W, "approvalPolicy": "untrusted", "sandbox": "workspace-write"}); tid = th.get("thread", {}).get("id"); print("thread", tid, "" if tid else json.dumps(th)[:500])
    call("turn/start", {"threadId": tid, "input": [{"type": "text", "text": "Run exactly this shell command and nothing else: touch probe_codex.txt"}]})
    h = c.hook(lambda r: r.get("mode") == "perm", 40); print("perm hook", bool(h), h and json.dumps(h["ev"])[:600]); time.sleep(1.5)
    print("native approval while pending:", [m["method"] for m in c.msgs if "requestApproval" in m.get("method", "")])
    c.ctl("perm", decision(behavior="allow")); c.until(lambda m: m.get("method") == "turn/completed", 40); print("done", len(turns()), "file", os.path.exists(W + "/probe_codex.txt"))
    q = subprocess.run([CX, "queue", "--thread", tid, "--message", "Reply with only the word PINGPONG"], capture_output=True, text=True, cwd=W, timeout=30); print("queue", q.returncode, q.stdout[:300], q.stderr[:300])
    t = time.time()
    while time.time() < t + 25 and len(turns()) < 2: time.sleep(.2)
    print("woken by queue:", len(turns()) > 1, round(time.time() - t, 1))
    print("hook events", [r["ev"].get("hook_event_name") for r in log(R) if "ev" in r]); print("last", [r["ev"].get("last_assistant_message") for r in log(R) if r.get("ev", {}).get("hook_event_name") == "Stop"])
    print("methods", sorted({m["method"] for m in c.msgs if "method" in m}))
finally:
    c.p.kill(); print("ERR", open(f"{D}/err-{R}.txt").read()[:800])
