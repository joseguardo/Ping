"""8 sesiones reales de Claude a la vez en 5 proyectos: 4 en terminales de Ping y 4 fuera.
Permisos, prompts cruzados, cola, reinicio de Ping y cierre. Usa Haiku y carpetas de prueba."""
import collections, json, os, pty, shutil, socket, subprocess, tempfile, threading, time, select, signal
R = os.path.dirname(os.path.dirname(os.path.abspath(__file__))); B = R + "/.build/release/"; W = R + "/spike/work/estres"
H = tempfile.mkdtemp(prefix="pr", dir="/private/tmp"); shutil.rmtree(W, ignore_errors=True); bad = 0
def ok(n, c, x=""):
    global bad; bad += not c; print("ok   " if c else "FALLO", n, "" if c else str(x)[:900], flush=True)
hook = lambda **k: [{"hooks": [{"type": "command", "command": f'"{B}ping-hook" claude', **k}]}]
SET = {"permissions": {"ask": ["Bash"]}, "hooks": {**{e: hook(timeout=5) for e in ("UserPromptSubmit", "PostToolUse", "PostToolUseFailure", "StopFailure", "SessionEnd")}, "PermissionRequest": hook(timeout=3600), **{e: hook(asyncRewake=True, timeout=86400) for e in ("Stop", "SessionStart")}}}
D = {}
for p in ("alfa", "beta", "gamma", "delta", "epsilon"):   # subcarpetas de un proyecto ya de confianza: Claude no pregunta
    d = D[p] = f"{W}/{p}"; os.makedirs(d + "/.claude"); json.dump(SET, open(d + "/.claude/settings.json", "w"))
env = {k: v for k, v in os.environ.items() if not k.startswith(("CLAUDE", "AI_AGENT"))}; env["TERM"] = "xterm-256color"
FL = ["--permission-mode", "default", "--model", "claude-haiku-5-5", "--setting-sources", "project"]; CL = os.path.expanduser("~/.local/bin/claude"); wrap = H + "/claude"
open(wrap, "w").write(f"#!/bin/sh\nPING_HOME={H} exec {CL} {' '.join(FL)} \"$@\"\n"); os.chmod(wrap, 0o755)
AE = {**env, "PING_HOME": H, "PING_CLAUDE_DIR": os.path.expanduser("~/.claude"), "PING_CODEX_DIR": H + "/x", "PING_TEST": "1", "PING_CLAUDE_BIN": wrap}
def up():
    global app; app = subprocess.Popen([B + "Ping"], env=AE, stderr=-3)
    for _ in range(100):
        try: cmd("st"); return
        except OSError: time.sleep(.05)
def cmd(t, sid="", **k):
    s = socket.socket(socket.AF_UNIX); s.settimeout(10); s.connect(H + "/ping.sock"); s.sendall((json.dumps({"test": t, "session": sid, **k}) + "\n").encode()); b = b""
    while not b.endswith(b"\n"): b += s.recv(65536)
    return json.loads(json.loads(b)["stdout"])
def ask(i): return f"Use the Bash tool to run exactly: printf clave-{i} > f{i}.txt . If it is denied do not retry. Then reply with only the word LISTO{i}."
PL = {0: "alfa", 1: "beta", 2: "gamma", 3: "epsilon", 4: "alfa", 5: "beta", 6: "gamma", 7: "delta"}; ext = {}; sid = {}; scr = collections.defaultdict(bytes)
def outside(i):
    pid, fd = pty.fork()
    if pid == 0: os.chdir(D[PL[i]]); os.execve(CL, [CL, *FL, ask(i)], {**env, "PING_HOME": H})
    ext[i] = (pid, fd)
    def rd():
        while True:
            try: b = os.read(fd, 65536)
            except OSError: return
            if not b: return
            scr[i] = (scr[i] + b)[-20000:]
    threading.Thread(target=rd, daemon=True).start()
def mine(): return {k: v for k, v in cmd("dump")["s"].items() if v["cwd"].startswith(W)}
def till(f, n):
    t = time.time()
    while time.time() < t + n:
        x = f()
        if x: return x
        time.sleep(.3)
def procs(): return [l for l in subprocess.run(["ps", "-axo", "pid,ppid,command"], capture_output=True, text=True).stdout.splitlines() if B + "ping-hook" in l and "ps -axo" not in l]
try:
    up()
    for i in range(8): cmd("claude", cwd=D[PL[i]], args=["--", ask(i)]) if i < 4 else outside(i)
    seen = {}; t = time.time()
    while time.time() < t + 90 and len(seen) < 8:
        for k in mine():
            x = cmd("st", k)
            if x["requests"]:
                i = int(x["body"].split("clave-")[1].split()[0]); sid[i] = k; seen[i] = x; cmd("deny" if i in (2, 6) else "allow", k)
        time.sleep(.2)
    ok("8 Claude reales piden permiso y cada tarjeta es la suya", len(seen) == 8, (sorted(seen), mine(), len(procs()), {k: scr[k][-600:] for k in ext if k not in seen}, [cmd("startterm", cwd=D[PL[i]])["text"][-300:] for i in range(4) if i not in seen]))
    ok("terminan todas", till(lambda: all(mine()[sid[i]]["st"] == "done" for i in sid), 60), mine()); m = mine()
    ok("el último mensaje es el de cada una", all(f"LISTO{i}" in m[sid[i]]["last"] for i in sid), {i: m[sid[i]]["last"] for i in sid})
    f = {i: os.path.exists(f"{D[PL[i]]}/f{i}.txt") for i in range(8)}; ok("lo permitido se hizo y lo denegado no", f == {i: i not in (2, 6) for i in range(8)}, f)
    ok("cada una en su proyecto", all(m[sid[i]]["project"] == D[PL[i]] for i in sid), {i: (m[sid[i]]["project"], m[sid[i]]["tree"]) for i in sid})
    th = [threading.Thread(target=cmd, args=("send", sid[i]), kwargs={"text": f"Reply with only the word ECO{i * 11}."}) for i in sid]; [x.start() for x in th]; [x.join() for x in th]
    time.sleep(.3); [cmd("send", sid[i], text=f"Reply with only the word COLA{i * 7}.") for i in (0, 5)]
    ok("8 prompts a la vez desde Ping: cada uno a su sesión", till(lambda: all(f"{'COLA' + str(i * 7) if i in (0, 5) else 'ECO' + str(i * 11)}" in v["last"] and v["st"] == "done" for i in sid for v in [mine()[sid[i]]]), 60), {i: (mine()[sid[i]]["st"], mine()[sid[i]]["last"]) for i in sid})
    app.kill(); app.wait(); time.sleep(2); ok("Ping cae: las 4 de fuera siguen vivas y esperando", len(procs()) >= 4 and all(os.waitpid(p, os.WNOHANG)[0] == 0 for p, _ in ext.values()), procs())
    os.write(ext[7][1], b"Reply with only the word OFFLINE."); time.sleep(.5); os.write(ext[7][1], b"\r"); time.sleep(8); up()
    ok("vuelve Ping: reaparecen y se reconectan", till(lambda: all(sid[i] in mine() for i in ext), 10)); time.sleep(3); x = mine()[sid[7]]; ok("se entera de lo que pasó mientras estaba cerrado", "OFFLINE" in x["last"], x)
    for i in ext: cmd("send", sid[i], text=f"Reply with only the word VUELTA{i}.")
    ok("y reciben prompts sin tocar nada", till(lambda: all(f"VUELTA{i}" in mine()[sid[i]]["last"] and mine()[sid[i]]["st"] == "done" for i in ext), 45), {i: (mine()[sid[i]]["st"], mine()[sid[i]]["last"], mine()[sid[i]]["notice"]) for i in ext})
    ok("una sola espera por sesión", len(procs()) == 4, procs())
    for i in (4, 5): os.write(ext[i][1], b"/exit"); time.sleep(.4); os.write(ext[i][1], b"\r")
    ok("al salir de Claude desaparecen", till(lambda: not {sid[4], sid[5]} & set(mine()), 12)); os.kill(ext[6][0], signal.SIGKILL); os.waitpid(ext[6][0], 0); ok("matada a lo bruto: también", till(lambda: sid[6] not in mine(), 8))
    app.kill(); app.wait(); os.kill(ext[7][0], signal.SIGKILL); os.waitpid(ext[7][0], 0); ok("con Ping cerrado y Claude muerto no quedan procesos", till(lambda: not procs(), 8), procs()); ok("ni ficheros de espera", not os.path.isdir(H + "/waiting") or not os.listdir(H + "/waiting"))
    t = time.time(); r = subprocess.run([CL, *FL, "-p", "Reply with only the word SOLO."], cwd=D["delta"], env={**env, "PING_HOME": H}, capture_output=True, text=True, timeout=60, stdin=-3); ok(f"claude -p con Ping cerrado no se cuelga ({time.time() - t:.0f} s)", "SOLO" in r.stdout, r); time.sleep(3); ok("ni deja procesos", not procs(), procs())
finally:
    for p, _ in ext.values():
        try: os.kill(p, signal.SIGKILL)
        except OSError: pass
    try:
        for i in range(4): cmd("startterm", cwd=D[PL[i]], close=True)
    except Exception: pass
    app.kill(); app.wait(); print("TODO BIEN" if not bad else f"{bad} fallos")
