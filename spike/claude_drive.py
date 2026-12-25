"""Imita a la extensión de VS Code: stream-json + permisos por stdio."""
import glob, json, os, subprocess, sys, threading, time
D = os.path.dirname(os.path.abspath(__file__)); W = D + "/work"
BIN = sorted(glob.glob(os.path.expanduser("~/.vscode/extensions/anthropic.claude-code-*/resources/native-binary/claude")))[-1]
class C:
    def __init__(s, run, mode="default"):
        s.run = run; s.msgs = []; s.t0 = time.time()
        env = {k: v for k, v in os.environ.items() if not k.startswith(("CLAUDE", "AI_AGENT"))}
        env.update(SPIKE_RUN=run, CLAUDE_CODE_ENTRYPOINT="claude-vscode")
        s.p = subprocess.Popen([BIN, "--output-format", "stream-json", "--verbose", "--input-format", "stream-json", "--permission-prompt-tool", "stdio",
            "--permission-mode", mode, "--model", "claude-haiku-5-5", "--setting-sources", "project"], cwd=W, env=env, stdin=-1, stdout=-1, stderr=open(f"{D}/err-{run}.txt", "w"), text=True, bufsize=1)
        threading.Thread(target=s.read, daemon=True).start()
        s.send({"type": "control_request", "request_id": "init", "request": {"subtype": "initialize"}})
    def read(s):
        for l in s.p.stdout:
            try: m = json.loads(l)
            except ValueError: continue
            m["_t"] = round(time.time() - s.t0, 2); s.msgs.append(m)
    def send(s, o): s.p.stdin.write(json.dumps(o) + "\n"); s.p.stdin.flush()
    def say(s, t): s.send({"type": "user", "message": {"role": "user", "content": t}, "parent_tool_use_id": None, "session_id": ""})
    def until(s, f, secs=60, start=0):
        end = time.time() + secs
        while time.time() < end:
            for m in s.msgs[start:]:
                if f(m): return m
            time.sleep(.05)
    def hook(s, f, secs=60):
        end = time.time() + secs
        while time.time() < end:
            for r in log(s.run):
                if f(r): return r
            time.sleep(.05)
    def ctl(s, n, v):
        p = f"{D}/ctl/{s.run}-{n}"; open(p + ".tmp", "w").write(v if isinstance(v, str) else json.dumps(v)); os.rename(p + ".tmp", p)
    def brief(s):
        for m in s.msgs:
            x = {k: v for k, v in m.items() if k in ("type", "subtype", "_t", "result", "request", "request_id", "permission_denials", "is_error")}
            if m["type"] in ("assistant", "user"): x["c"] = m["message"]["content"]
            if m["type"] == "control_response" or m.get("subtype") == "init": x = {"_t": m["_t"], "type": m["type"], "short": 1}
            print(json.dumps(x, ensure_ascii=False)[:700])
def log(run):
    try: return [json.loads(l) for l in open(f"{D}/log-{run}.jsonl")]
    except FileNotFoundError: return []
def decision(**k): return {"hookSpecificOutput": {"hookEventName": "PermissionRequest", "decision": k}}
isperm = lambda m: m["type"] == "control_request" and m["request"].get("subtype") == "can_use_tool"
isres = lambda m: m["type"] == "result"
