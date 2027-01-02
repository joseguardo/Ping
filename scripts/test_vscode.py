#!/usr/bin/env python3
"""Prueba la unión de Ping con VS Code: una compañera falsa (el mismo protocolo que vscode/extension.js), la de verdad
sobre un `vscode` simulado, y el registro de sesiones de Claude. En una carpeta temporal. Uso: swift build && scripts/test_vscode.py"""
import json, os, shutil, socket, subprocess, sys, tempfile, threading, time
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__))); B = os.environ.get("BUILD", ROOT + "/.build/debug") + "/"
H = os.path.realpath(tempfile.mkdtemp(prefix="pv", dir="/tmp")); S = H + "/claude/sessions"; os.makedirs(S); os.makedirs(H + "/claude/ide"); os.makedirs(H + "/codex")
ENV = {**os.environ, "SHELL": "/bin/zsh", "ZDOTDIR": H, "PING_HOME": H, "PING_CLAUDE_DIR": H + "/claude", "PING_CODEX_DIR": H + "/codex", "PING_TEST": "1", "PING_CLAUDE_BIN": H + "/claude-falso"}
open(H + "/claude-falso", "w").write('#!/usr/bin/env python3\nimport json, sys, time\njson.dump(sys.argv[1:], open("args.json", "w")); time.sleep(30)\n'); os.chmod(H + "/claude-falso", 0o755)
U = "vscode://anthropic.claude-code/open"; bad = 0
def ok(n, c, x=""):
    global bad; bad += not c; print("ok  " if c else "FALLO", n, "" if c else x, flush=True)
def conn(): s = socket.socket(socket.AF_UNIX); s.settimeout(8); s.connect(H + "/ping.sock"); return s
def cmd(t, sid="s1", **k):
    s = conn(); s.sendall((json.dumps({"test": t, "session": sid, **k}) + "\n").encode()); return json.loads(json.loads(s.makefile().readline())["stdout"])
def hook(ev, sid, **k):
    s = conn(); s.sendall((json.dumps({"agent": "claude", "event": {"session_id": sid, "cwd": "/x/api", "hook_event_name": ev, **k}}) + "\n").encode()); time.sleep(.05); return s
def freed(s, t=.3):
    s.settimeout(t)
    try: return bool(s.recv(4096))
    except (TimeoutError, socket.timeout): return False   # antes de Python 3.10 son distintos
def till(f, t=4):
    end = time.time() + t
    while time.time() < end:
        x = f()
        if x: return x
        time.sleep(.05)
    return f()
def reg(sid, st, cwd="/x/api", at=None, **k):
    json.dump({"pid": os.getpid(), "sessionId": sid, "cwd": cwd, "kind": "interactive", "entrypoint": "claude-vscode", "status": st, "statusUpdatedAt": (at or time.time()) * 1000, **k}, open(S + "/.t", "w")); os.rename(S + "/.t", f"{S}/{sid}.json")
class Window:
    """Una ventana con la compañera. `answer`: True, False, o None para no contestar; "corta" para cerrarse."""
    def __init__(s, folder, mode="", answer=True, claude=True):
        s.got = []; s.answer = answer; s.c = conn(); s.c.settimeout(None); s.hello(folder, mode, claude); threading.Thread(target=s.run, daemon=True).start(); time.sleep(.1)
    def put(s, o): s.c.sendall((json.dumps(o) + "\n").encode())
    def hello(s, folder, mode="", claude=True): s.put({"editor": "hello", "folders": [folder], "focused": True, "mode": mode, "claude": claude})
    def run(s):
        try:
            for l in s.c.makefile():
                o = json.loads(l); s.got.append({k: v for k, v in o.items() if k != "id"})
                if s.answer == "corta": return s.close()
                if s.answer is not None: s.put({"editor": "ack", "id": o["id"], "ok": s.answer})
        except (OSError, ValueError): pass
    def close(s):
        try: s.c.shutdown(socket.SHUT_RDWR)
        except OSError: pass
def folder(n): os.makedirs(f"{H}/{n}"); return f"{H}/{n}"
def lock(d): json.dump({"pid": os.getpid(), "workspaceFolders": [d], "ideName": "Visual Studio Code"}, open(H + "/claude/ide/1.lock", "w"))
A = subprocess.Popen([B + "Ping"], env=ENV, stderr=subprocess.DEVNULL); till(lambda: os.path.exists(H + "/ping.sock")); time.sleep(.3)
try:
    # Sesiones nuevas
    N = folder("uno dos"); w = Window(N); cmd("jumps"); cmd("plus", cwd=N); till(lambda: w.got); time.sleep(.2); x = cmd("jumps")
    ok("«+»: la pide a la ventana, sin enlace ni formulario", w.got == [{"do": "new", "prompt": ""}] and x["log"] == [N] and x["opening"] == x["creating"] == x["note"] == "", (w.got, x))
    cmd("plus", cwd=N, form=True); ok("«+» con ⌥: formulario", cmd("jumps")["creating"] == N and len(w.got) == 1)
    cmd("start", cwd=N, text="a & «b»\n2"); till(lambda: len(w.got) > 1); time.sleep(.2); x = cmd("jumps"); ok("con prompt: llega entero y cierra el formulario", w.got[1:] == [{"do": "new", "prompt": "a & «b»\n2"}] and x["creating"] == "", (w.got, x))
    x = cmd("fits"); ok("modo sin saber: normal en VS Code, plan en terminal", (x["plan"], x["free"], x["normal"]) == (False, False, True), x)
    w.hello(N, "plan"); time.sleep(.1); x = cmd("fits"); ok("VS Code en modo plan: plan allí, normal en terminal", (x["mode"], x["plan"], x["free"], x["normal"]) == ("plan", True, False, False), x)
    w.got.clear(); cmd("start", cwd=N, text="x", plan=True); ok("modo plan que coincide: VS Code", till(lambda: w.got) == [{"do": "new", "prompt": "x"}], w.got); time.sleep(.2)
    w.got.clear(); cmd("start", cwd=N, text="x"); a = N + "/args.json"; till(lambda: os.path.exists(a) and os.path.getsize(a), 15); time.sleep(.1); ok("modo que no coincide: terminal con el modo pedido", json.load(open(a)) == ["--permission-mode", "default", "--", "x"] and not w.got, w.got); cmd("startterm", cwd=N, close=True)
    cmd("plus", cwd=N); ok("«+» no mira el modo", till(lambda: w.got) == [{"do": "new", "prompt": ""}], w.got); time.sleep(.2)
    w.answer = False; w.got.clear(); cmd("jumps"); cmd("plus", cwd=N); time.sleep(.5); x = cmd("jumps"); ok("si la ventana dice que no: enlace", x["log"] == [N, N, U] and len(w.got) == 1, x)
    reg("n1", "idle", N); till(lambda: not cmd("jumps")["opening"]); w.close(); time.sleep(.2); ok("ventana cerrada: olvida el modo", cmd("fits")["mode"] == "")
    P = folder("corta"); w = Window(P, answer="corta"); cmd("jumps"); cmd("plus", cwd=P); time.sleep(4); x = cmd("jumps"); ok("se corta a medias: no manda también el enlace, y avisa", x["log"] == [P] and x["creating"] == P and x["note"], x)
    P = folder("muda"); w = Window(P, answer=None); cmd("jumps"); cmd("plus", cwd=P); time.sleep(1); reg("m1", "idle", P); x = till(lambda: (lambda x: not x["opening"] and x)(cmd("jumps")), 8); ok("no contesta pero la abre: la da por creada, sin enlace", x and x["creating"] != P and x["note"] == "" and U not in x["log"] and len(w.got) == 1, x); w.close()
    P = folder("cerrada"); cmd("jumps"); cmd("plus", cwd=P); time.sleep(.4); x = cmd("jumps"); w = Window(P); till(lambda: w.got); ok("carpeta sin abrir: la abre y espera a su ventana", x["log"] == [P] and x["opening"] == P and w.got == [{"do": "new", "prompt": ""}] and U not in cmd("jumps")["log"], (x, w.got)); w.close(); time.sleep(.2)
    P = folder("enlace"); lock(P); cmd("plus", cwd=P); time.sleep(.3); ok("sin compañera: enlace, como antes", cmd("jumps")["log"] == [P, U]); reg("e1", "idle", P); till(lambda: not cmd("jumps")["opening"])
    P = folder("sin claude"); w = Window(P, claude=False); lock(P); cmd("plus", cwd=P); time.sleep(.3); ok("ventana sin Claude: no se le pide", not w.got and cmd("jumps")["log"] == [P, U]); reg("e2", "idle", P); till(lambda: not cmd("jumps")["opening"]); w.close(); time.sleep(.2)
    # Mensajes a una sesión abierta
    P = folder("msj"); w = Window(P); reg("v1", "idle", P); cmd("sync"); cmd("jumps"); cmd("send", "v1", text="hola\n«x»"); till(lambda: w.got); time.sleep(.2); x = cmd("jumps"); n = cmd("st", "v1")["notice"]
    ok("mensaje: copia y pide pegarlo en esa sesión", w.got == [{"do": "paste", "session": "v1", "text": "hola\n«x»"}] and x["log"] == ["copia:hola\n«x»", P] and "Pegado" in n, (w.got, x, n))
    w.answer = False; cmd("send", "v1", text="z"); time.sleep(.4); x = cmd("jumps"); n = cmd("st", "v1")["notice"]; ok("si no puede pegar: abre la sesión y queda el ⌘V", x["log"] == ["copia:z", P, U + "?session=v1"] and "⌘V" in n, (x, n)); w.close()
    # Estado según el registro
    BASH = lambda c: dict(tool_name="Bash", tool_input={"command": c}); t0 = time.time() - 60
    def ask(i, c): return hook("PermissionRequest", i, **BASH(c))
    reg("r1", "busy", at=t0); cmd("sync"); p = ask("r1", "a"); reg("r1", "waiting", waitingFor="permission prompt"); time.sleep(.7); ok("diálogo abierto en los dos sitios: la tarjeta sigue", cmd("st", "r1")["requests"] == 1)
    t = time.time(); reg("r1", "busy"); till(lambda: cmd("st", "r1")["requests"] == 0); d = time.time() - t; x = cmd("st", "r1"); ok(f"contestado en VS Code: la tarjeta se va ({d:.1f} s)", d < 1.6 and x["st"] == "run" and freed(p), (d, x))
    p, q = ask("r1", "a"), ask("r1", "b"); reg("r1", "waiting"); time.sleep(.7); reg("r1", "busy"); till(lambda: cmd("st", "r1")["requests"] == 0); ok("dos a la vez: se van las dos", freed(p) and freed(q))
    p = ask("r1", "a"); reg("r1", "waiting"); time.sleep(.7); reg("r1", "busy"); q = ask("r1", "b"); time.sleep(1.3); ok("la que llega justo después se queda", freed(p) and not freed(q) and cmd("st", "r1")["requests"] == 1); cmd("allow", "r1"); freed(q)
    p = ask("r1", "a"); reg("r1", "waiting"); time.sleep(.7); reg("r1", "busy"); time.sleep(.05); reg("r1", "waiting"); time.sleep(1.2); ok("un parpadeo entre dos diálogos no la cierra", cmd("st", "r1")["requests"] == 1); cmd("deny", "r1"); freed(p)
    reg("r2", "busy", at=t0); cmd("sync"); p = ask("r2", "a"); time.sleep(1.2); ok("sin haber visto el diálogo no se cierra", cmd("st", "r2")["requests"] == 1); reg("r2", "waiting"); time.sleep(.7); reg("r2", "idle"); till(lambda: cmd("st", "r2")["requests"] == 0); x = cmd("st", "r2"); ok("interrumpida en el diálogo: terminado", x["st"] == "done" and freed(p), x)
    reg("r3", "busy", at=t0); cmd("sync"); reg("r3", "waiting", waitingFor="input needed"); till(lambda: cmd("st", "r3")["st"] == "wait"); x = cmd("st", "r3"); ok("espera algo que Ping no ha recibido: «te espera»", x["st"] == "wait" and x["requests"] == 0 and x["mode"] == "min", x)
    reg("r3", "busy"); till(lambda: cmd("st", "r3")["st"] == "run"); ok("y al contestar, «trabajando»", cmd("st", "r3")["st"] == "run")
    # La compañera de verdad, sobre un vscode simulado
    if not shutil.which("node"): print("--   sin node: no se prueba vscode/extension.js")
    else:
        P = folder("real"); js = H + "/real.js"; open(js, "w").write("""
const Module = require("module"), fs = require("fs"), [,, ext, dir] = process.argv, load = Module._load; let text = "", tabs = 1, log = [];
const ev = () => ({ dispose() {} }), tab = { input: { viewType: "mainThreadWebview-claudeVSCodePanel" } }, note = (x) => { log.push(x); fs.writeFileSync(dir + "/log.json", JSON.stringify(log)); };
const vs = { workspace: { workspaceFolders: [{ uri: { scheme: "file", fsPath: dir } }], getConfiguration: () => ({ inspect: () => ({ globalValue: "bypassPermissions" }), get: () => false }), onDidChangeWorkspaceFolders: ev, onDidChangeConfiguration: ev },
  window: { state: { focused: true }, tabGroups: { get all() { return [{ tabs: Array(tabs).fill(tab) }]; }, activeTabGroup: { activeTab: tab } }, onDidChangeWindowState: ev }, extensions: { getExtension: () => ({ isActive: false, activate: async () => note("activa") }), onDidChange: ev },
  env: { clipboard: { readText: async () => fs.readFileSync(dir + "/clip", "utf8") } }, commands: { executeCommand: async (...a) => { if (a[1] === "nueva") tabs++; note(a); } } };
Module._load = function (n, ...r) { return n === "vscode" ? vs : load.call(this, n, ...r); };
require(ext).activate({ subscriptions: [] });
"""); open(P + "/clip", "w").write("hola ñ"); n = subprocess.Popen(["node", js, ROOT + "/vscode/extension.js", P], env=ENV); L = lambda: json.load(open(P + "/log.json")) if os.path.exists(P + "/log.json") else []
        def fresh(): os.path.exists(P + "/log.json") and os.remove(P + "/log.json")
        try:
            ok("compañera: conecta; sin permiso, «sin restricciones» no cuenta", till(lambda: cmd("fits")["mode"] == "default"), cmd("fits")); O = "claude-vscode.editor.open"
            cmd("jumps"); cmd("start", cwd=P, text="eh ñ"); till(lambda: len(L()) > 1); time.sleep(.2); x = cmd("jumps"); ok("compañera: activa Claude y abre la sesión con el prompt", L() == ["activa", [O, None, "eh ñ"]] and x["log"] == [P] and not x["opening"], (L(), x))
            for i in ("c1", "nueva"): reg(i, "idle", P)
            cmd("sync"); PASTE = ["editor.action.clipboardPasteAction"]; cmd("send", "c1", text="hola ñ"); till(lambda: PASTE in L()); time.sleep(.2); ok("compañera: pega en la sesión", L()[-2:] == [[O, "c1"], PASTE] and "Pegado" in cmd("st", "c1")["notice"], L())
            k = L().count(PASTE); cmd("send", "c1", text="otro"); time.sleep(1); ok("compañera: si el portapapeles es otro, no pega", L().count(PASTE) == k and "⌘V" in cmd("st", "c1")["notice"], L())
            cmd("send", "nueva", text="hola ñ"); time.sleep(1); ok("compañera: si la sesión se está cargando, no pega", L().count(PASTE) == k and "⌘V" in cmd("st", "nueva")["notice"], L())
            A.kill(); A.wait(); A = subprocess.Popen([B + "Ping"], env=ENV, stderr=subprocess.DEVNULL); time.sleep(.5); ok("compañera: vuelve a conectar al reabrir Ping", till(lambda: cmd("fits")["mode"] == "default", 5))
        finally: n.kill()
finally: A.kill(); A.wait(); shutil.rmtree(H, ignore_errors=True)
print("\n" + ("TODO BIEN" if not bad else f"{bad} fallos")); sys.exit(bool(bad))
