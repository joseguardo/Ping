from claude_drive import *
which = sys.argv[1]; R = f"{which}-{int(time.time())}"
perm = lambda c: c.hook(lambda r: r.get("mode") == "perm", 40)
def native(m, **k): return {"type": "control_response", "response": {"subtype": "success", "request_id": m["request_id"], "response": k}}
def out(*a): print(which, *a)
c = C(R, "plan" if which == "plan" else "default")
try:
    if which == "native":
        c.say("Run exactly this bash command and nothing else: touch probe_native.txt")
        n = c.until(isperm, 40); time.sleep(1); t = time.time()
        c.send(native(n, behavior="allow", updatedInput=n["request"]["input"]))
        k = c.hook(lambda r: "killed" in r, 6); out("hook killed by signal:", k and k["killed"], "after", k and round(k["t"] - t, 2))
        out("result", bool(c.until(isres, 30)))
    if which == "ask":
        c.say("Use the AskUserQuestion tool now to ask me one question: 'Which color?' with options Red and Blue. Then reply with only my answer.")
        h = perm(c); ti = h["ev"]["tool_input"]; out("tool", h["ev"]["tool_name"], json.dumps(ti)[:500])
        q = ti["questions"][0]["question"]
        c.ctl("perm", decision(behavior="allow", updatedInput={**ti, "answers": {q: "Blue"}}))
        out("result", (c.until(isres, 40) or {}).get("result"))
    if which == "plan":
        c.say("Plan how to create a file hello.txt containing hi. Do not explore. Write a one-line plan and call ExitPlanMode right away. After approval create the file.")
        h = perm(c); seen = 0
        for i in range(5):
            if not h: break
            out("tool", h["ev"]["tool_name"], h["ev"].get("permission_mode"), json.dumps(h["ev"]["tool_input"])[:600])
            c.ctl("perm", decision(behavior="allow", updatedInput=h["ev"]["tool_input"])); seen = h["t"]
            h = c.hook(lambda r: r.get("mode") == "perm" and r["t"] > seen, 12)
            if c.until(isres, .1): break
        out("result", (c.until(isres, 20) or {}).get("result"), "file", os.path.exists(W + "/hello.txt"))
    if which == "deny":
        c.say("Run exactly this bash command once: touch probe_deny.txt . If it is refused, quote the refusal text verbatim and stop.")
        perm(c); c.ctl("perm", decision(behavior="deny", message="Denied by the user from Ping"))
        out("result", (c.until(isres, 40) or {}).get("result"), "file", os.path.exists(W + "/probe_deny.txt"))
    if which == "always":
        c.say("Run exactly this bash command and nothing else: touch probe_always.txt"); h = perm(c)
        sug = h["ev"].get("permission_suggestions"); out("suggestions", json.dumps(sug)[:500])
        rule = {**[s for s in sug if s["type"] == "addRules"][0], "destination": "session"}
        c.ctl("perm", decision(behavior="allow", updatedPermissions=[rule])); c.until(isres, 40); k = len(c.msgs); a = len([r for r in log(R) if r.get("mode") == "perm"])
        c.say("Run exactly the same command again"); c.until(isres, 40, k)
        out("asked again:", len([r for r in log(R) if r.get("mode") == "perm"]) > a)
    if which == "idle":
        c.say("Reply with only: one"); c.until(isres, 40); c.hook(lambda r: r.get("ev", {}).get("hook_event_name") == "Stop"); k = len(c.msgs)
        c.say("Reply with only: two"); c.until(isres, 40, k); time.sleep(1)
        w = [r["pid"] for r in log(R) if r.get("mode") == "rewake"]
        alive = lambda: sum(subprocess.run(["ps", "-p", str(p)], capture_output=True).returncode == 0 for p in w)
        out("waiters", len(w), "alive after 2nd turn", alive()); t = time.time(); c.p.stdin.close()
        try: c.p.wait(8); out("exit on stdin close after", round(time.time() - t, 1))
        except subprocess.TimeoutExpired: out("still open 8s after stdin close; waiters alive", alive())
        c.p.terminate(); t = time.time()
        try: c.p.wait(8); out("exit on SIGTERM after", round(time.time() - t, 1))
        except subprocess.TimeoutExpired: out("ignores SIGTERM")
        time.sleep(1); out("waiters alive at end", alive(), "| Stop keys", sorted([r for r in log(R) if r.get("mode") == "rewake"][0]["ev"]))
finally:
    if c.p.poll() is None: c.p.kill()
