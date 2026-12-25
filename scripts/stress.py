#!/usr/bin/env python3
"""Prueba de estrés de Ping, en una carpeta temporal y sin tocar tus sesiones ni tu configuración.
Uso: swift build -c release && scripts/stress.py [parte ...]   (sin partes: todas)"""
import collections, concurrent.futures as cf, json, os, random, resource, shutil, signal, socket, subprocess, sys, tempfile, threading, time
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__))); B = os.environ.get("BUILD", ROOT + "/.build/release") + "/"
random.seed(7); bad = 0
def ok(n, c, x=""):
    global bad; bad += not c; print("ok   " if c else "FALLO", n, "" if c else str(x)[:400], flush=True)
class Lab:
    """Un Ping aislado con el límite de ficheros que launchd da a la app instalada (256)."""
    def __init__(s):
        s.H = tempfile.mkdtemp(prefix="ps", dir="/private/tmp"); os.makedirs(s.H + "/claude/sessions"); os.makedirs(s.H + "/codex")
        s.env = {**os.environ, "SHELL": "/bin/zsh", "ZDOTDIR": s.H, "PING_HOME": s.H, "PING_CLAUDE_DIR": s.H + "/claude", "PING_CODEX_DIR": s.H + "/codex", "PING_TEST": "1"}
        s.kids = []; s.up()
    def up(s):
        s.app = subprocess.Popen([B + "Ping"], env=s.env, stderr=subprocess.DEVNULL, preexec_fn=lambda: resource.setrlimit(resource.RLIMIT_NOFILE, (256, resource.getrlimit(resource.RLIMIT_NOFILE)[1])))
        t = time.time()
        while time.time() < t + 8:
            try: c = s.conn()
            except OSError: time.sleep(.05); continue
            c.sendall(b'{"test": "st"}\n'); r = got(c, 60); d = time.time() - t
            if d > 3 or not r: ok(f"arranque: contesta en {d:.1f} s", False, r)
            return
    def conn(s, t=10):
        c = socket.socket(socket.AF_UNIX); c.settimeout(t); c.connect(s.H + "/ping.sock"); return c
    def raw(s, ev, sid, agent="claude", **k):
        """Como ping-hook, pero sin crear un proceso."""
        c = s.conn(); c.sendall((json.dumps({"agent": agent, "event": {"session_id": sid, "cwd": "/x/api", "hook_event_name": ev, **k}}) + "\n").encode()); return c
    def cmd(s, t, sid="s", **k):
        c = s.conn(); c.sendall((json.dumps({"test": t, "session": sid, **k}) + "\n").encode()); return json.loads(got(c)["stdout"])
    def hook(s, ev, sid, **k):
        p = subprocess.Popen([B + "ping-hook", "claude"], env=s.env, stdin=-1, stdout=-1, stderr=-1); s.kids.append(p)
        p.stdin.write(json.dumps({"session_id": sid, "cwd": "/x/api", "hook_event_name": ev, **k}).encode()); p.stdin.close(); p.stdin = None; return p
    def cpu(s, t=2):
        f = lambda: sum(float(x) * m for x, m in zip(reversed(subprocess.run(["ps", "-o", "time=", "-p", str(s.app.pid)], capture_output=True, text=True).stdout.strip().split(":")), (1, 60, 3600)))
        a = f(); time.sleep(t); return (f() - a) / t * 100
    def fds(s): return len(subprocess.run(["lsof", "-p", str(s.app.pid)], capture_output=True, text=True).stdout.splitlines())
    def rss(s): return int(subprocess.run(["ps", "-o", "rss=", "-p", str(s.app.pid)], capture_output=True, text=True).stdout) // 1024
    def down(s):
        for p in s.kids + [s.app]:
            if p.poll() is None: p.kill()
            p.wait()
        shutil.rmtree(s.H, ignore_errors=True)
def got(c, t=10):
    c.settimeout(t); b = b""
    while not b.endswith(b"\n"):
        try: d = c.recv(65536)
        except TimeoutError: return None
        if not d: return {}
        b += d
    c.close(); return json.loads(b)
def till(f, n=8):
    t = time.time()
    while time.time() < t + n:
        x = f()
        if x: return x
        time.sleep(.05)
    return f()
def ms(f): t = time.time(); f(); return (time.time() - t) * 1000
def perm(n): return dict(tool_name="Bash", tool_input={"command": f"cmd {n}"})
def decision(r): return json.loads(r["stdout"])["hookSpecificOutput"]["decision"]["behavior"] if r and r.get("stdout") else None

def muchas(L):
    """300 sesiones en 40 proyectos, todas esperando un prompt a la vez."""
    N = 300; w = {}
    try:
        for i in range(N): w[i] = L.raw("Stop", f"m{i}", cwd=f"/x/p{i % 40}", last_assistant_message=f"fin {i}")
    except OSError as e: ok("aceptar 300 sesiones", False, e)
    try: n = till(lambda: (lambda x: x if x >= N else 0)(len(L.cmd("dump")["s"])), 5)
    except OSError as e: n = 0; print("     ", repr(e))
    ok(f"{N} sesiones a la vez, por encima del límite de 256 ficheros", n == N, f"Ping ve {n}")
    if n != N: print("      CPU", round(L.cpu()), "%"); return
    x = L.cmd("projects")["p"]; ok("40 proyectos con sus sesiones", len(x) == 40 and all({int(i[1:]) % 40 for i in p["ids"]} == {int(p["name"][1:])} for p in x))
    ids = list(range(N)); random.shuffle(ids)
    with cf.ThreadPoolExecutor(16) as ex: list(ex.map(lambda i: L.cmd("send", f"m{i}", text=f"prompt-{i}-ñ"), ids))
    r = {i: got(c) for i, c in w.items()}; mal = [i for i in ids if not r[i] or not r[i].get("stderr", "").endswith(f"\n\nprompt-{i}-ñ") or r[i]["code"] != 2]
    ok("300 prompts: cada uno a su sesión y solo a ella", not mal, mal[:5])
    ok("todas pasan a trabajando", collections.Counter(s["st"] for s in L.cmd("dump")["s"].values()) == {"run": N})
    L.cmd("ui", mode="panel"); time.sleep(.5); l = sorted(ms(lambda: L.cmd("st")) for _ in range(60)); ok(f"panel abierto con 300: responde en {l[30]:.0f} ms (peor {l[-1]:.0f})", l[30] < 100 and l[-1] < 1000, l[-3:])
    def ev(i): return ms(lambda: got(L.raw("PostToolUse", f"m{i % N}", cwd=f"/x/p{i % 40}", tool_response="z" * 5000, **perm(i))))
    t = time.time()
    with cf.ThreadPoolExecutor(24) as ex: l = sorted(ex.map(ev, range(3000)))
    ok(f"3000 avisos seguidos: {3000 / (time.time() - t):.0f}/s, el peor {l[-1]:.0f} ms", l[-1] < 2000, l[-3:])
    for v in (False, True):
        L.cmd("ui", mode="panel", vertical=v); time.sleep(1); c = L.cpu(3); ok(f"300 sesiones trabajando, panel {'vertical' if v else 'horizontal'} abierto: CPU {c:.0f} %, {L.rss()} MB", c < (60 if v else 25), c)
    L.cmd("ui", vertical=False)
    for i in range(N): got(L.raw("SessionEnd", f"m{i}"))
    ok("al cerrarlas no queda ninguna", till(lambda: not L.cmd("dump")["s"])); ok("ni ficheros abiertos", till(lambda: L.fds() < 110), L.fds())

def rafaga(L):
    """Avisos simultáneos con procesos ping-hook de verdad."""
    N = 200
    with cf.ThreadPoolExecutor(N) as ex: ps = list(ex.map(lambda i: L.hook("PermissionRequest", f"r{i}", **perm(i)), range(N)))
    n = till(lambda: (lambda x: x if x == N else 0)(L.cmd("dump")["requests"]), 10) or L.cmd("dump")["requests"]
    ok(f"{N} permisos en el mismo instante: llegan todos", n == N, f"llegan {n}; {sum(p.poll() is not None for p in ps)} hooks se rindieron")
    want = {i: random.choice(["allow", "deny"]) for i in range(N)}; o = list(range(N)); random.shuffle(o)
    with cf.ThreadPoolExecutor(12) as ex: list(ex.map(lambda i: L.cmd(want[i], f"r{i}"), o))
    def fin(i):
        try: return decision({"stdout": ps[i].communicate(timeout=5)[0].decode()})
        except subprocess.TimeoutExpired: return "colgado"
    r = {i: fin(i) for i in o}; mal = {i: (want[i], r[i]) for i in o if r[i] != want[i]}
    ok("cada decisión llega a su petición, sin cruces", not mal, mal); ok("no queda ninguna tarjeta", L.cmd("st")["all"] == 0 and L.cmd("st")["mode"] == "min")
    ps = [L.hook("PermissionRequest", f"k{i}", **perm(i)) for i in range(60)]; till(lambda: L.cmd("st")["all"] == 60)
    for p in ps: p.kill()
    ok("60 agentes cancelan de golpe: desaparecen sus tarjetas", till(lambda: L.cmd("st")["all"] == 0), L.cmd("st")["all"])

def orden(L):
    """Avisos que llegan tarde, repetidos o cruzados."""
    w = L.raw("Stop", "o1", last_assistant_message="fin"); time.sleep(.1); got(L.raw("PostToolUse", "o1", **perm(1)))
    ok("aviso de herramienta que llega después de terminar: sigue terminado", L.cmd("st", "o1")["st"] == "done", L.cmd("st", "o1")["st"])
    p = L.raw("PermissionRequest", "o2", agent_id="sub", **perm(2)); w2 = L.raw("Stop", "o2"); time.sleep(.2); x = L.cmd("st", "o2")
    ok("un subagente en segundo plano pide permiso y la sesión termina: la tarjeta sigue", x["requests"] == 1 and x["st"] == "wait", x)
    L.cmd("allow", "o2"); ok("y se puede contestar", decision(got(p, 1)) == "allow"); x = L.cmd("st", "o2")["st"]; ok("al contestar vuelve a terminado", x == "done", x)
    a = L.raw("PermissionRequest", "o3", **perm(3)); b = L.raw("PermissionRequest", "o3", **perm(4)); time.sleep(.1); L.cmd("allow", "o3"); x = L.cmd("st", "o3")
    ok("dos permisos de la misma sesión: queda el otro", decision(got(a, 1)) == "allow" and x["requests"] == 1 and x["st"] == "wait", x); L.cmd("deny", "o3"); ok("y se contesta aparte", decision(got(b, 1)) == "deny")
    got(L.raw("UserPromptSubmit", "o4", prompt="x"))
    for i in range(20): L.cmd("send", "o4", text=f"cola {i}")
    r = [got(L.raw("Stop", "o4")).get("stderr", "").split("\n\n")[-1] for _ in range(20)]; ok("20 prompts en cola: en orden y sin perder ninguno", r == [f"cola {i}" for i in range(20)], r)
    f = L.H + "/claude/sessions/1.json"; reg = lambda st, dt: open(f, "w").write(json.dumps({"pid": os.getpid(), "sessionId": "o5", "cwd": "/x/api", "kind": "interactive", "entrypoint": "cli", "status": st, "statusUpdatedAt": (time.time() + dt) * 1000}))
    reg("busy", 0); got(L.raw("UserPromptSubmit", "o5", prompt="x")); L.cmd("sync"); L.cmd("send", "o5", text="pendiente"); reg("idle", 3); L.cmd("sync"); x = L.cmd("st", "o5")
    ok("interrumpes con Esc y había un prompt en cola: Ping avisa de que no ha salido", x["st"] == "done" and "En cola: se enviará al terminar" != x["notice"], x)
    r = got(L.raw("Stop", "o5"), 2); ok("y sale en cuanto puede", r and r.get("stderr", "").endswith("pendiente"), r); os.remove(f)

def scripts(L):
    """`claude -p` y programas del SDK: no se les puede hacer esperar."""
    for n, e in (("abierto", L.env), ("cerrado", {**L.env, "PING_HOME": L.H + "/no"})):
        t = time.time(); p = subprocess.Popen([B + "ping-hook", "claude"], env={**e, "CLAUDE_CODE_ENTRYPOINT": "sdk-cli"}, stdin=-1, stdout=-1, stderr=-1); L.kids.append(p)
        try: r = p.communicate(json.dumps({"session_id": "sdk", "cwd": "/x", "hook_event_name": "Stop"}).encode(), 3); ok(f"con Ping {n} no espera", (p.returncode, *r) == (0, b"", b""), r)
        except subprocess.TimeoutExpired: ok(f"con Ping {n} no espera", False)
    ok("y no sale en el panel", "sdk" not in L.cmd("dump")["s"])
    a = L.raw("PermissionRequest", "sb", agent_id="x", **perm(1)); time.sleep(.1); got(L.raw("PostToolUse", "sb", agent_id="x", **perm(1))); x = L.cmd("st", "sb"); ok("permiso de un subagente contestado en VS Code: deja de esperarte", x["st"] == "run" and not x["requests"], x); a.close()

def basura(L):
    """Datos rotos, conexiones a medias y Ping colgado."""
    half = [L.conn() for _ in range(40)]
    for c in half: c.sendall(b'{"agent":"claude","ev')
    for j in [b"\n", b"\x00\xff\xfe\n", b"[]\n", b"null\n", b'{"agent":"x","event":{}}\n', b'{"agent":"claude","event":{"session_id":7,"hook_event_name":"Stop"}}\n', b'{"agent":"claude","event":{"session_id":"","hook_event_name":"Nuevo"}}\n', b"[" * 200000 + b"\n"] + [random.randbytes(3000) + b"\n" for _ in range(60)]:
        try: c = L.conn(); c.sendall(j); c.close()
        except OSError: pass
    ok("mensajes rotos: sigue vivo y responde", L.app.poll() is None and L.cmd("st")["all"] == 0)
    for c in half: c.close()
    odd = {"tool_name": 5, "tool_input": "texto", "cwd": 9, "permission_suggestions": {}}
    c = L.raw("PermissionRequest", "b1", **odd); time.sleep(.1); L.cmd("allow", "b1"); ok("petición con formato inesperado: se puede contestar", decision(got(c, 1)) == "allow")
    nm = "👩‍💻\u202e\x07<b>" * 500; got(L.raw("UserPromptSubmit", "b2", prompt=nm, cwd="/x/" + "ñ/" * 300)); L.cmd("ui", mode="panel"); time.sleep(.3); ok("nombres rarísimos: el panel aguanta", ms(lambda: L.cmd("st")) < 1000); L.cmd("ui")
    try:
        c = L.conn(); z = b"x" * (1 << 20)
        for _ in range(40): c.sendall(z)
    except OSError: pass
    ok("40 MB sin fin: corta y sigue", ms(lambda: L.cmd("st")) < 2000); ok("ficheros liberados", till(lambda: L.fds() < 110, 3), L.fds())
    L.app.send_signal(signal.SIGSTOP)
    try:
        for n, k in (("pequeño", 10), ("de 2 MB", 2_000_000)):
            p = L.hook("PostToolUse", "b3", tool_response="z" * k, **perm(1)); t = time.time()
            try: r = p.wait(6)
            except subprocess.TimeoutExpired: r = None; p.kill()
            ok(f"Ping colgado: un aviso {n} no frena al agente ({time.time() - t:.1f} s)", r == 0 and time.time() - t < 2.5)
    finally: L.app.send_signal(signal.SIGCONT)
    ok("al volver, responde", ms(lambda: L.cmd("st")) < 2000)

def reinicio(L):
    """Ping se cierra de golpe con sesiones esperando."""
    N = 40; ps = [L.hook("Stop", f"q{i}", cwd=f"/x/p{i % 8}", last_assistant_message=f"fin {i}") for i in range(N)]; pm = [L.hook("PermissionRequest", f"qp{i}", **perm(i)) for i in range(10)]
    till(lambda: len(L.cmd("dump")["s"]) == N + 10); L.app.kill(); L.app.wait()
    ok("los permisos pendientes vuelven al agente al momento", all(p.wait(3) == 0 for p in pm)); time.sleep(1); L.up()
    n = till(lambda: (lambda x: x if x >= N else 0)(len(L.cmd("dump")["s"])), 8) or len(L.cmd("dump")["s"]); ok("tras reiniciar Ping, las 40 sesiones se reconectan solas", n == N, f"{n} de {N}")
    if n < N: return
    for i in range(N): L.cmd("send", f"q{i}", text=f"tras-{i}")
    def fin(p):
        try: return p.communicate(timeout=3)[1].decode()
        except subprocess.TimeoutExpired: return ""
    r = [fin(p) for p in ps]; ok("y reciben su prompt", all(x.endswith(f"\n\ntras-{i}") for i, x in enumerate(r)), [i for i, x in enumerate(r) if not x.endswith(f"tras-{i}")])

def terminales(L):
    """60 terminales reales en 20 carpetas, 12 escupiendo texto sin parar."""
    D = [f"{L.H}/pro {i}/sub" for i in range(20)]
    for d in D: os.makedirs(d)
    t = time.time()
    for i in range(60): L.cmd("termin", cwd=D[i % 20], add=i >= 20, text=f"pwd > t{i // 20}.txt; tty >> t{i // 20}.txt\r")
    f = lambda: [open(f"{d}/t{j}.txt").read().split("\n")[:2] for d in D for j in range(3) if os.path.exists(f"{d}/t{j}.txt")]
    till(lambda: len(f()) == 60 and all(len(x) == 2 and x[1] for x in f()), 25); x = f()
    ok(f"60 terminales abiertas en {time.time() - t:.1f} s", len(x) == 60 and L.app.poll() is None, len(x))
    ok("cada una en su carpeta y con su propia tty", collections.Counter(a[0] for a in x) == {d: 3 for d in D} and len({a[1] for a in x}) == 60, x[:3])
    pids = [p for l in L.cmd("dump")["terms"].values() for p in l]
    for d in D[:12]: L.cmd("termin", cwd=d, text="yes 'texto de relleno para la terminal'\r")
    L.cmd("ui", mode="panel", project=D[0]); time.sleep(2); l = sorted(ms(lambda: L.cmd("st")) for _ in range(40)); ok(f"12 terminales a tope: Ping responde en {l[20]:.0f} ms (peor {l[-1]:.0f})", l[-1] < 1500, l[-4:])
    c = L.raw("PermissionRequest", "tt", **perm(1)); t = time.time(); till(lambda: L.cmd("st")["all"]); L.cmd("allow", "tt"); ok(f"y un permiso va y vuelve en {(time.time() - t) * 1000:.0f} ms", decision(got(c, 3)) == "allow")
    for d in D[:12]: L.cmd("termin", cwd=d, text="\x03")
    L.cmd("termin", cwd=D[0], text="echo fin=$((6*7))\r"); ok("Ctrl+C las para y siguen sirviendo", till(lambda: "fin=42" in L.cmd("startterm", cwd=D[0])["text"], 15)); print("      memoria", L.rss(), "MB")
    L.cmd("ui")
    for d in D:
        for _ in range(3): L.cmd("startterm", cwd=d, close=True)
    alive = lambda: [p for p in pids if subprocess.run(["ps", "-p", str(p)], capture_output=True).returncode == 0]
    ok("al cerrarlas no queda ningún proceso", till(lambda: not alive(), 6), alive()); ok("ni ficheros abiertos", till(lambda: L.fds() < 130, 4), L.fds())

def caos(L):
    """25 s de sesiones simultáneas haciendo de todo, comparando con lo que debería verse."""
    stop = time.time() + float(os.environ.get('CAOS', 25)); fail = []; done = collections.Counter()
    def vida(i):
        r = random.Random(i); sid = f"c{i}"; cwd = f"/x/p{i % 12}"
        def st(): return L.cmd("st", sid)
        try:
            while time.time() < stop:
                got(L.raw("UserPromptSubmit", sid, prompt=f"tarea {i}", cwd=cwd)); a = st()
                if a["st"] != "run": fail.append((sid, "run", a["st"]))
                for _ in range(r.randrange(4)):
                    n = r.random(); c = L.raw("PermissionRequest", sid, cwd=cwd, **perm(n)); a = till(lambda: (lambda x: x if x["st"] == "wait" else 0)(st()), 4)
                    if not a or a["body"] != f"cmd {n}": fail.append((sid, "wait", a)); continue
                    k = r.choice(["allow", "deny", "alli", "muere"]); done[k] += 1
                    if k == "alli": got(L.raw("PostToolUse", sid, cwd=cwd, **perm(n)))
                    elif k == "muere": c.close()
                    else: L.cmd(k, sid)
                    if k in ("allow", "deny") and decision(got(c, 4)) != k: fail.append((sid, k))
                    if not till(lambda: st()["st"] == "run", 4): fail.append((sid, "vuelve a run", k, st()["st"]))
                q = r.random() < .4
                if q: L.cmd("send", sid, text=f"q-{sid}")
                w = L.raw("Stop", sid, cwd=cwd, last_assistant_message=f"hecho {i}")
                if not q:
                    if not till(lambda: st()["st"] == "done", 4): fail.append((sid, "done", st()))
                    L.cmd("send", sid, text=f"q-{sid}")
                g = got(w, 4); done["prompts"] += 1
                if not g or not g.get("stderr", "").endswith(f"q-{sid}"): fail.append((sid, "prompt", g))
            if r.random() < .5: got(L.raw("SessionEnd", sid)); return None
            return sid
        except Exception as e: fail.append((sid, repr(e)))
    ui = threading.Thread(target=lambda: [(L.cmd("ui", mode=random.choice(["panel", "min"]), select=random.choice([None, "c1", "c9"])), time.sleep(.2)) for _ in iter(lambda: time.time() < stop, False)]); ui.start()
    with cf.ThreadPoolExecutor(50) as ex: live = {x for x in ex.map(vida, range(50)) if x}
    ui.join(); ok(f"50 sesiones a la vez, {sum(done.values())} acciones: todo cuadra", not fail, (len(fail), fail[:4])); x = L.cmd("dump")
    ok("al final solo quedan las que siguen abiertas", set(x["s"]) == live and x["requests"] == 0, set(x["s"]) ^ live); print("      ", dict(done), L.rss(), "MB")

parts = [muchas, rafaga, orden, scripts, basura, reinicio, terminales, caos]
for f in parts:
    if sys.argv[1:] and f.__name__ not in sys.argv[1:]: continue
    print(f"\n{f.__name__}: {f.__doc__}", flush=True); L = Lab()
    try: f(L)
    except Exception as e: ok(f.__name__ + " se interrumpe", False, repr(e) + f" · Ping {'vivo' if L.app.poll() is None else 'MUERTO ' + str(L.app.returncode)}")
    finally: L.down()
print("\n" + ("TODO BIEN" if not bad else f"{bad} fallos")); sys.exit(bool(bad))
