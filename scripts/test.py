#!/usr/bin/env python3
"""Prueba Ping de extremo a extremo con eventos falsos, en una carpeta temporal.
No toca la configuración ni las sesiones reales. Uso: swift build && scripts/test.py"""
import json, os, re, shutil, signal, socket, subprocess, sys, tempfile, time, unicodedata
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__))); B = os.environ.get("BUILD", ROOT + "/.build/debug") + "/"
H = tempfile.mkdtemp(prefix="ping", dir="/tmp"); os.makedirs(H + "/claude/sessions"); os.makedirs(H + "/codex")
ENV = {**os.environ, "SHELL": "/bin/zsh", "ZDOTDIR": H, "PING_HOME": H, "PING_CLAUDE_DIR": H + "/claude", "PING_CODEX_DIR": H + "/codex", "PING_TEST": "1"}
FAKE = H + "/claude-falso"; ENV["PING_CLAUDE_BIN"] = FAKE   # apunta sus argumentos, se registra como sesión y espera
open(FAKE, "w").write("""#!/usr/bin/env python3
import json, os, sys, time
V = sys.argv[1:]; L = "%s/nube.jsonl"   # la nube: resume, crea la sesión o la trae, y lo apunta
if "-p" in V or "--cloud" in V or "--teleport" in V:
    k = "-p" if "-p" in V else V[0]; e = {"do": k, "args": V, "cwd": os.getcwd(), "bundle": os.environ.get("CCR_FORCE_BUNDLE"), "in": sys.stdin.read() if k == "-p" else ""}
    open(L, "a").write(json.dumps(e) + "\\n")
    F = os.path.dirname(L) + "/falla" + k
    if k == "-p":
        time.sleep(1.5)
        if os.path.exists(F): sys.exit("sin saldo")
        print(json.dumps({"is_error": False, "result": "TRASPASO de prueba"})); sys.exit()
    if os.path.exists(F): print("Error: nube apagada"); sys.exit(1)
    if k == "--cloud": print("Created cloud session: x\\nView: https://claude.ai/code/session_01Prueba99?from=cli&m=0\\nResume with: claude --teleport session_01Prueba99"); sys.exit()
    time.sleep(30); sys.exit()
json.dump({"pid": os.getpid(), "sessionId": "n1", "cwd": os.getcwd(), "name": "Nueva", "kind": "interactive", "entrypoint": "cli", "status": "idle", "statusUpdatedAt": time.time() * 1000}, open("%s/claude/sessions/7.json", "w"))
json.dump({"cwd": os.getcwd(), "args": sys.argv[1:]}, open("args.tmp", "w")); os.rename("args.tmp", "args.json")
import select, tty
tty.setcbreak(0); print("\\x1b[?2004h", end="", flush=True); end = time.time() + 40
try:
    while time.time() < end:
        if select.select([0], [], [], .2)[0]: open("%s/tecleado", "ab").write(os.read(0, 65536))
except KeyboardInterrupt: pass
print("\\x1b[?2004l", end="", flush=True)
""" % (H, H, H)); os.chmod(FAKE, 0o755)
bad = 0
def ok(n, c, x=""):
    global bad; bad += not c; print("ok  " if c else "FALLO", n, "" if c else x)
def app():
    p = subprocess.Popen([B + "Ping"], env=ENV, stderr=subprocess.DEVNULL)
    for _ in range(100):
        if os.path.exists(H + "/ping.sock"): break
        time.sleep(.05)
    time.sleep(.3); return p
def hook(agent, ev, sid="s1", **k):
    p = subprocess.Popen([B + "ping-hook", agent], env=ENV, stdin=-1, stdout=-1, stderr=-1, text=True)
    p.stdin.write(json.dumps({"session_id": sid, "cwd": "/x/api", "hook_event_name": ev, **k})); p.stdin.close(); p.stdin = None; time.sleep(.15); return p
def end(p, t=3):
    try: o, e = p.communicate(timeout=t); return p.returncode, o, e
    except subprocess.TimeoutExpired: return None, "", ""
def cmd(t, sid="s1", **k):
    s = socket.socket(socket.AF_UNIX); s.connect(H + "/ping.sock"); s.sendall((json.dumps({"test": t, "session": sid, **k}) + "\n").encode())
    b = b""
    while not b.endswith(b"\n"):
        c = s.recv(65536)
        if not c: raise RuntimeError("respuesta cortada")
        b += c
    return json.loads(json.loads(b)["stdout"])
def dec(p): return json.loads(end(p)[1])["hookSpecificOutput"]["decision"]
BASH = dict(tool_name="Bash", tool_input={"command": "npm run x", "n": 1, "b": True})
RULE = {"type": "addRules", "behavior": "allow", "destination": "localSettings", "rules": [{"toolName": "Bash", "ruleContent": "npm run x"}]}
ok("app cerrada: sale con 0 y sin salida", end(hook("claude", "PermissionRequest", **BASH)) == (0, "", ""))
A = app()
try:
    src = {f: open(f"{ROOT}/Sources/Ping/{f}").read() for f in os.listdir(ROOT + "/Sources/Ping")}; S = r'"((?:[^"\\]|\\.)*)"'
    en = dict(re.findall(S + r":\s*" + S, src.pop("Lang.swift").split("let english", 1)[1])); used = {k for t in src.values() for k in re.findall(r"\bT\(" + S, t)}
    x = (sorted(used - set(en)), sorted(set(en) - used), [k for k in en if k.count("%@") != en[k].count("%@")]); ok(f"traducciones: {len(used)} textos, ninguno falta ni sobra", len(used) > 90 and x == ([], [], []), x)
    x = cmd("config"); base = (x["dark"], x["light"])
    old = [dict(zip("bg fg strong dim hair off hov acid accent acidDim corner busy head grid code quote inverse onAcid onAccent".split(), v)) for v in (
        [0x070807, 0xD9DDD4, 0xFFFFFF, 0x878D80, 0x30332D, 0x282B25, 0x12140F, 0xC8FF2E, 0xC8FF2E, 0x5D7717, 0xD9DDD4, 0xAAB39D, 0x10120E, 0x131512, 0x151813, 0xA6AC9F, 0, 0, 0],
        [0xFFFFFF, 0x14181C, 0, 0x5C6873, 0xCFD8DF, 0xDDE5EB, 0xE6F2FF, 0x1A9CFF, 0x0055FF, 0xA6D4FF, 0x0055FF, 0x4E5D69, 0xF3F7FA, 0xF1F5F8, 0xF3F7FA, 0x46525D, 0xFFFFFF, 0, 0])]
    ok("colores: los originales no cambian ningún tono", base == tuple(old), base)
    def lum(c): return sum(k * (v / 12.92 if v <= .04045 else ((v + .055) / 1.055) ** 2.4) for k, v in zip((.2126, .7152, .0722), ((c >> s & 255) / 255 for s in (16, 8, 0))))
    def con(a, b): a, b = sorted((lum(a), lum(b))); return (b + .05) / (a + .05)
    for l, m in ((False, "dark"), (True, "light")):
        poor = []; ps = cmd("config", light=l)["presets"]
        for p in ps[1:] + ["000000/FFFFFF", "FFFFFF/000000", "808080/808080", "767676/7A7A7A", "FF0000/00FF00", "0000FF/FF0000", "FFFF00/FFFFFF", "FFFFFF/FFFF00", "000000/00000A"]:
            x = cmd("config", pair=p); t = x[m]; f = lambda a, b: con(t[a], t[b])
            low = {k: round(v, 2) for k, v in {**{k: f(k, "bg") for k in ("fg", "strong", "dim", "quote", "accent")}, "onAcid": f("onAcid", "acid"), "onAccent": f("onAccent", "accent"), "inverse": f("inverse", "fg")}.items() if v < 4.5}
            if low or f("acid", "bg") < 1.5 or t["bg"] != int(p[:6], 16) or [c for i, c in enumerate(x["ansi"]) if i and con(c, t["bg"]) < 4.5]: poor.append((p, low))
        ok(f"colores: todo se lee con cualquier combinación ({m})", not poor and len(ps) == 5, poor)
        x = cmd("config", pair="FF0000/00FF00"); o = "dark" if l else "light"; ok(f"colores: cambiar un modo no toca el otro ({m})", x[m] != old[l] and x[o] == old[not l], x)
        x = cmd("config", pair="rojo"); ok(f"colores: rechaza lo que no es un color ({m})", not x["ok"] and x[m]["bg"] == 0xFF0000, x)
        x = cmd("config", pair=""); ok(f"colores: restablecer devuelve los originales ({m})", (x["dark"], x["light"]) == base, x)
    cmd("config", light=False)
    x = cmd("config"); ok("sonido: Tink de serie", (x["sound"], x["tone"], x["file"]) == (True, "Tink", ""), x)
    x = cmd("config", tone="Glass"); ok("sonido: al elegirlo suena", x["tone"] == "Glass" and x["sound"] and x["playing"], x)
    x = cmd("config", tone=""); ok("sonido: «Ninguno» lo apaga y recuerda el anterior", not x["sound"] and not x["playing"] and x["tone"] == "Glass", x)
    for f, a in (("mío %@.wav", []), ("tono.mp3", ["-c:a", "libmp3lame"])):
        if not shutil.which("ffmpeg"): print("--   sin ffmpeg: no se prueba", f); continue
        subprocess.run(["ffmpeg", "-v", "error", "-f", "lavfi", "-i", "sine=frequency=440:duration=7", "-af", "volume=0.01", *a, f"{H}/{f}"], check=True)
        x = cmd("config", file=f"{H}/{f}"); os.remove(f"{H}/{f}"); y = cmd("config", play=True)
        ok(f"sonido propio: {f} suena aunque se borre el original", x["ok"] and x["sound"] and y["playing"] and y["seconds"] > 6 and [unicodedata.normalize("NFC", n) for n in [y["file"], *os.listdir(H + "/sound")]] == [f, f], (x, y))
    if shutil.which("ffmpeg"):
        time.sleep(5.3); ok("sonido propio: se corta a los 5 segundos", not cmd("config")["playing"])
        x = cmd("config", file=f"{H}/sound/tono.mp3"); ok("sonido propio: volver a elegir la copia no la pierde", x["ok"] and os.listdir(H + "/sound") == ["tono.mp3"], x)
        open(H + "/falso.mp3", "w").write("esto no es audio"); cmd("config", tone="Pop"); x = cmd("config", file=H + "/falso.mp3"); ok("sonido propio: rechaza lo que no es audio sin cambiar nada", not x["ok"] and (x["tone"], x["file"]) == ("Pop", "tono.mp3"), x)
        shutil.rmtree(H + "/sound"); x = cmd("config", tone="/"); ok("sonido propio: si falta la copia, suena Tink", x["playing"] and x["seconds"] < 2, x)
    cmd("config", tone="Tink")
    ok("socket solo para el usuario", os.stat(H + "/ping.sock").st_mode & 0o777 == 0o600, oct(os.stat(H + "/ping.sock").st_mode))
    end(hook("claude", "UserPromptSubmit", prompt="Arregla el login")); ok("trabajando", cmd("st")["st"] == "run" and cmd("st")["name"] == "Arregla el login", cmd("st"))
    p = hook("claude", "PermissionRequest", **BASH, permission_suggestions=[RULE, {"type": "setMode", "mode": "acceptEdits"}])
    x = cmd("st"); ok("te espera, con tarjeta y comando completo", (x["st"], x["mode"], x["body"]) == ("wait", "card", "npm run x"), x)
    x = cmd("allow"); ok("permitir", dec(p) == {"behavior": "allow"} and x["st"] == "run" and x["mode"] == "min", x)
    p = hook("claude", "PermissionRequest", **BASH, permission_suggestions=[RULE, {"type": "setMode", "mode": "acceptEdits"}]); cmd("always")
    ok("siempre: solo la regla, no el cambio de modo", dec(p) == {"behavior": "allow", "updatedPermissions": [RULE]})
    p = hook("claude", "PermissionRequest", **BASH); cmd("deny"); ok("denegar", dec(p)["behavior"] == "deny")
    p = hook("claude", "PermissionRequest", "a1", **BASH); o = hook("claude", "PermissionRequest", "a2", **BASH); x = cmd("auto", "a1")
    ok("aprobar todo: suelta lo pendiente, solo en esa sesión", dec(p) == {"behavior": "allow"} and x["free"] and x["requests"] == 0 and cmd("st", "a2")["requests"] == 1 and not cmd("st", "a2")["free"], x)
    p = hook("claude", "PermissionRequest", "a1", **BASH, permission_suggestions=[RULE]); x = cmd("st", "a1"); ok("aprobar todo: contesta solo y no guarda reglas", dec(p) == {"behavior": "allow"} and x["st"] == "run", x)
    for n, i in [("ExitPlanMode", {"plan": "x"}), ("AskUserQuestion", {"questions": [{"question": "¿?", "options": [{"label": "a"}]}]}), ("AskUserQuestion", {})]:
        p = hook("claude", "PermissionRequest", "a1", tool_name=n, tool_input=i); ok(f"aprobar todo: {n} sigue esperándote", p.poll() is None and cmd("st", "a1")["requests"] == 1); cmd("deny", "a1"); end(p)
    cmd("auto", "a1", on=False); p = hook("claude", "PermissionRequest", "a1", **BASH); ok("aprobar todo: se apaga", p.poll() is None and cmd("st", "a1")["requests"] == 1); cmd("auto", "a1"); end(p)
    end(hook("claude", "SessionEnd", "a1")); p = hook("claude", "PermissionRequest", "a1", **BASH); ok("aprobar todo: no sobrevive a la sesión", cmd("st", "a1")["requests"] == 1); end(hook("claude", "SessionEnd", "a1")); end(p)
    end(hook("claude", "SessionEnd", "a2")); end(o); end(hook("claude", "UserPromptSubmit", "a3", prompt="x", permission_mode="bypassPermissions")); ok("reconoce el modo sin restricciones de Claude", cmd("st", "a3")["free"])
    end(hook("claude", "UserPromptSubmit", "a3", prompt="x", permission_mode="default")); ok("y cuándo se quita", not cmd("st", "a3")["free"]); end(hook("claude", "SessionEnd", "a3"))
    Q = {"questions": [{"question": "¿Color?", "options": [{"label": "Rojo"}, {"label": "Azul"}], "multiSelect": False}]}
    p = hook("claude", "PermissionRequest", tool_name="AskUserQuestion", tool_input=Q); cmd("answer", answers={"¿Color?": "Azul"})
    ok("pregunta", dec(p) == {"behavior": "allow", "updatedInput": {**Q, "answers": {"¿Color?": "Azul"}}})
    p = hook("claude", "PermissionRequest", tool_name="ExitPlanMode", tool_input={"plan": "x"}); cmd("allow"); ok("plan", dec(p) == {"behavior": "allow", "updatedInput": {"plan": "x"}})
    P = {"plan": "x", "planFilePath": "/p.md"}; p = hook("claude", "PermissionRequest", tool_name="ExitPlanMode", tool_input=P); cmd("editplan", text="mi «versión»\n2"); ok("plan editado", dec(p) == {"behavior": "allow", "updatedInput": {"plan": "mi «versión»\n2", "planFilePath": "/p.md"}})
    p = hook("claude", "PermissionRequest", tool_name="ExitPlanMode", tool_input=P); cmd("revise", text="usa \"beta\""); d = dec(p); ok("pedir cambios en el plan", d["behavior"] == "deny" and 'usa "beta"' in d["message"] and "ExitPlanMode" in d["message"], d)
    L = {"plan": "línea\n" * 20000}; p = hook("claude", "PermissionRequest", tool_name="ExitPlanMode", tool_input=L); out = {}
    import threading; th = threading.Thread(target=lambda: out.update(d=json.loads(end(p, 15)[1])["hookSpecificOutput"]["decision"])); th.start(); cmd("allow"); th.join(16); ok("plan de 120 KB llega entero", out.get("d", {}).get("updatedInput") == L)
    p = hook("claude", "PermissionRequest", **BASH); q = hook("claude", "PermissionRequest", sid="s2", **BASH); ok("dos sesiones en cola", cmd("st")["all"] == 2)
    end(hook("claude", "PostToolUse", **BASH)); ok("respondido en VS Code: se cierra solo esa tarjeta", end(p) == (0, "", "") and cmd("st")["requests"] == 0 and cmd("st", "s2")["requests"] == 1)
    q.kill(); time.sleep(.2); ok("el agente cancela: desaparece", cmd("st")["all"] == 0)
    w = hook("claude", "Stop", last_assistant_message="Listo"); x = cmd("st"); ok("terminado, con mensaje", (x["st"], x["last"]) == ("done", "Listo"), x)
    w2 = hook("claude", "Stop", last_assistant_message="Listo"); ok("solo una espera por sesión", end(w) == (0, "", "") and w2.poll() is None)
    x = cmd("send", text="sigue"); r = end(w2); ok("prompt a sesión inactiva", r[0] == 2 and r[2].endswith("sigue") and x["st"] == "run", (r, x))
    x = cmd("send", text="luego"); ok("prompt a sesión ocupada: en cola", "En cola" in x["notice"], x)
    x = cmd("config", lang="en"); y = cmd("send", text="luego"); cmd("config", lang="es"); z = cmd("send", text="luego")
    ok("idioma: los avisos salen en el elegido", x["lang"] == "en" and y["notice"].startswith("Queued") and "En cola" in z["notice"], (x, y, z)); end(hook("claude", "Stop")); end(hook("claude", "Stop"))
    r = end(hook("claude", "Stop")); ok("se entrega al terminar", r[0] == 2 and r[2].endswith("luego") and cmd("st")["st"] == "run", r)
    w = hook("claude", "Stop"); cmd("send", text="mira", files=["/tmp/a b.png", "/x.pdf"]); r = end(w); ok("adjuntos por ruta", r[2].endswith("mira\n\nArchivos adjuntos (ábrelos antes de responder):\n- /tmp/a b.png\n- /x.pdf"), r)
    w = hook("claude", "Stop"); cmd("ui", mode="panel", select="s1"); time.sleep(.5); x = cmd("keys", text="a⇧b"); time.sleep(.2); ok("Mayús+Intro: salto de línea, sin enviar", x["text"] == "a\nb" and w.poll() is None, x)
    cmd("keys", text="\n"); r = end(w); ok("Intro: envía el texto con su salto de línea", r[0] == 2 and r[2].endswith("a\nb"), r); cmd("ui")
    w = hook("claude", "Stop"); end(hook("claude", "UserPromptSubmit", prompt="y")); ok("escribir en la sesión libera la espera", end(w) == (0, "", ""))
    w = hook("claude", "Stop"); end(hook("claude", "SessionEnd")); ok("cerrar sesión la quita", end(w) == (0, "", "") and cmd("st")["st"] == "none")
    # Al terminar, el hilo se abre solo.
    v = lambda i="e1": (lambda x: (x["st"], x["mode"], x["selected"], x["popped"]))(cmd("st", i)); cmd("ui"); cmd("jumps")
    w = hook("claude", "Stop", "e1", last_assistant_message="Hecho"); x = cmd("jumps")["log"]; ok("al terminar: no coge el teclado", x == [], x); ok("al terminar: abre su hilo", v() == ("done", "panel", "e1", "e1"), v())
    w2 = hook("claude", "Stop", "e2"); ok("al terminar: no cambia el hilo abierto", v("e2") == ("done", "panel", "e1", "e1"), v("e2"))
    cmd("back", "e1"); ok("al terminar: volver lleva a la pastilla, y el otro sigue en FIN", v() == ("idle", "min", "", "") and v("e2")[0] == "done", (v(), v("e2")))
    end(hook("claude", "UserPromptSubmit", "e1", prompt="x")); end(w); w = hook("claude", "Stop", "e1"); p = hook("claude", "PermissionRequest", "e3", **BASH)
    ok("al terminar: un permiso pasa por delante del hilo que se abrió solo", v() == ("done", "card", "", ""), v()); cmd("allow", "e3"); end(p); ok("al terminar: contestado, vuelve a la pastilla con su FIN", v() == ("done", "min", "", ""), v())
    end(hook("claude", "UserPromptSubmit", "e1", prompt="x")); end(w); w = hook("claude", "Stop", "e1"); cmd("send", "e1", text="sigue"); ok("al terminar: responder cierra el hilo", end(w)[0] == 2 and v() == ("run", "min", "", ""), v())
    w = hook("claude", "Stop", "e1"); end(hook("claude", "UserPromptSubmit", "e1", prompt="x")); end(w); ok("al terminar: seguir en otro sitio cierra el hilo", v() == ("run", "min", "", ""), v())
    end(hook("claude", "StopFailure", "e1", error="x")); ok("al terminar: un error no abre nada", v() == ("error", "min", "", ""), v())
    p = hook("claude", "PermissionRequest", "e4", **BASH, agent_id="sub"); w = hook("claude", "Stop", "e4"); x = v("e4"); cmd("allow", "e4"); end(p); ok("al terminar: con un permiso de subagente pendiente, se abre al contestarlo", x[:2] == ("wait", "card") and v("e4") == ("done", "panel", "e4", "e4"), (x, v("e4"))); cmd("back", "e4")
    cmd("ui", mode="panel", select="e4"); x = cmd("jumps")["log"]; ok("abrir una sesión a mano sí lo coge", x == ["teclado:e4"], x)
    cmd("ui", mode="panel"); w3 = hook("claude", "Stop", "e5"); ok("al terminar: con el panel abierto no lo cambia", v("e5") == ("done", "panel", "", ""), v("e5")); cmd("ui")
    c = socket.socket(socket.AF_UNIX); c.connect(H + "/ping.sock"); c.sendall((json.dumps({"agent": "claude", "resume": time.time(), "unseen": True, "event": {"session_id": "e6", "cwd": "/x/api", "hook_event_name": "Stop"}}) + "\n").encode()); time.sleep(.2)
    ok("al terminar: al reconectar tras reiniciar Ping no abre nada", v("e6") == ("done", "min", "", ""), v("e6")); c.close()
    R = lambda st, dt=0: json.dump({"pid": os.getpid(), "sessionId": "e7", "cwd": "/x/api", "kind": "interactive", "entrypoint": "cli", "status": st, "statusUpdatedAt": (time.time() + dt) * 1000}, open(H + "/claude/sessions/e7.json", "w"))
    R("busy"); cmd("sync"); R("idle", 5); cmd("sync"); ok("al terminar: también si solo lo dice el registro de Claude", v("e7") == ("done", "panel", "e7", "e7"), v("e7")); os.remove(H + "/claude/sessions/e7.json")
    for i in range(1, 8): end(hook("claude", "SessionEnd", f"e{i}"))
    ok("al terminar: cerrar la sesión cierra su hilo", v("e7") == ("none", "min", "", ""), v("e7"))
    # Atajo para minimizar o abrir.
    cmd("ui"); w = hook("claude", "Stop", "k1"); cmd("ui", mode="panel", select="k1"); time.sleep(.5); cmd("keys", "k1", text="medio"); time.sleep(.2); cmd("toggle"); time.sleep(.4)
    ok("atajo: minimiza sin dar por vista la sesión", v("k1") == ("done", "min", "k1", ""), v("k1"))
    cmd("toggle"); time.sleep(.5); x = cmd("keys", "k1", text=""); ok("atajo: al abrir vuelve a la sesión con lo escrito", v("k1")[1:3] == ("panel", "k1") and x["text"] == "medio", (v("k1"), x))
    cmd("keys", "k1", text="\n"); r = end(w); cmd("ui", mode="panel", select="k1"); time.sleep(.5); x = cmd("keys", "k1", text=""); ok("atajo: lo enviado no vuelve a salir", r[0] == 2 and x["text"] == "", (r, x))
    cmd("ui", mode="panel"); cmd("toggle"); w = hook("claude", "Stop", "k1"); ok("atajo: una sesión que termina se queda en FIN", v("k1") == ("done", "min", "", ""), v("k1"))
    p = hook("claude", "PermissionRequest", "k2", **BASH); x = v("k2"); cmd("allow", "k2"); end(p); w2 = hook("claude", "Stop", "k2"); ok("atajo: un permiso sale igual y al contestarlo vuelve la pastilla", x[:2] == ("wait", "card") and v("k2") == ("done", "min", "", ""), (x, v("k2")))
    p = hook("claude", "PermissionRequest", "k3", **BASH); cmd("toggle"); x = v("k3"); cmd("toggle"); ok("atajo: minimiza y abre una tarjeta sin contestarla", x[:2] == ("wait", "min") and v("k3")[1] == "card" and p.poll() is None, (x, v("k3")))
    cmd("allow", "k3"); end(p); end(hook("claude", "UserPromptSubmit", "k1", prompt="x")); end(w); w = hook("claude", "Stop", "k1"); ok("atajo: tras abrirlo, las que terminan vuelven a abrir su hilo", v("k1") == ("done", "panel", "k1", "k1"), v("k1"))
    for i in range(1, 4): end(hook("claude", "SessionEnd", f"k{i}"))
    cmd("ui"); C, O, S_, M = (1 << n for n in (18, 19, 17, 20)); sc = lambda t: cmd("shortcut", set=t)["name"]
    ok("atajo: ⌃⌥P de serie", cmd("shortcut")["name"] == "⌃⌥P", cmd("shortcut")); ok("atajo: admite dos modificadores o una tecla F", (sc(f"40:{S_ | M}:K"), sc("96:0:F5"), sc(f"41:{C | M}::")) == ("⇧⌘K", "F5", "⌃⌘:"))
    x = [sc(t) for t in (f"8:{M}:C", f"19:{O}:2", f"0:{O | S_}:A", "0:0:A", "hola", "")]; ok("atajo: rechaza los que quitarían teclas a otras apps", x == [""] * 6, x); sc(f"35:{C | O}:P")
    # Dictado, sin micrófono: `voice` hace de oído.
    V = lambda do="", sid="d2", **k: cmd("voice", sid, do=do, **k)
    def field(sid): time.sleep(.3); return cmd("keys", sid, text="")["text"]
    def talk(text, sid="d2", **k): V("press", sid); time.sleep(.4); V("say", sid, text=text); time.sleep(.1); return V("press", sid, end=text, **k)
    x = [cmd("shortcut", dictate=t) for t in (f"35:{C | O}:P", f"40:{C | O}:K", "", f"2:{C | O}:D")]; ok("dictar: ⌃⌥D de serie; se cambia y se quita, pero no puede repetir el otro atajo", [y["dictate"] for y in x] == ["⌃⌥D", "⌃⌥K", "", "⌃⌥D"] and "⌃⌥P" in x[0]["note"] and not x[1]["note"], x)
    for n in ("k1", "k2", "k3", "s2", "e1", "e2", "e3", "e4"): end(hook("claude", "SessionEnd", n))
    d1 = hook("claude", "Stop", "d1"); time.sleep(.2); cmd("ui"); d2 = hook("claude", "Stop", "d2"); time.sleep(.2); cmd("ui"); cmd("jumps")
    V("press"); time.sleep(.4); x = V(); j = cmd("jumps")["log"]; ok("dictar: abre la última sesión, escucha y coge el teclado", (x["state"], x["mode"], x["selected"], x["on"]) == ("listening", "panel", "d2", True) and "teclado:voz" in j, (x, j))
    V("say", text="hola"); time.sleep(.1); V("say", text="hola mundo"); x = field("d2"); ok("dictar: el texto sale mientras hablas", x == "hola mundo", x)
    x = V("release"); time.sleep(.1); y = V("press", end="Hola, mundo."); ok("dictar: mantener pulsado para al soltar, sin enviar", y["state"] in ("idle", "listening") and d2.poll() is None, (x, y)); V("esc")
    cmd("keys", "d2", text="⇧"); x = field("d2"); talk("otra cosa"); y = field("d2"); ok("dictar: se añade a lo que ya había", y == x + "otra cosa" and V()["state"] == "idle", (x, y))
    V("press"); V("release"); time.sleep(.5); x = V(); ok("dictar: un toque corto sigue escuchando", x["state"] == "listening", x)
    V("say", text="uno"); time.sleep(.2); cmd("keys", "d2", text="z"); time.sleep(.3); x = V(); V("say", text="uno dos"); y = field("d2"); ok("dictar: si escribes, para y no pisa tu texto", x["state"] == "idle" and not x["on"] and y.endswith("unoz"), (x, y))
    V("press"); time.sleep(.3); V("say", text="tres"); x = V("esc", end="Tres.", auto=True); y = field("d2"); ok("dictar: Esc para, conserva el texto y no lo envía", x["state"] == "idle" and y.endswith("unoz Tres.") and d2.poll() is None, (x, y))
    for how, do in (("Esc", lambda: V("esc")), ("un clic", lambda: V("click")), ("el atajo", lambda: V("press")), ("escribir", lambda: cmd("keys", "d2", text="k")), ("minimizar", lambda: cmd("toggle"))):
        x = talk("cuatro"); do(); time.sleep(1.2); y = V(); ok(f"envío automático: lo cancela {how}", x["state"] == "sending(3)" and y["state"] == "idle" and "cuatro" in y["unsent"] and d2.poll() is None, (x, y))
    cmd("ui", mode="panel", select="d2"); time.sleep(.3); talk("cinco"); V("click"); x = V("tap"); V("click"); y = V("tap"); V("esc"); ok("envío automático: el clic en el micrófono que lo cancela no vuelve a dictar", (x["state"], y["state"]) == ("idle", "listening"), (x, y))
    V("press"); time.sleep(.2); x = V("press", end=""); ok("envío automático: sin decir nada no envía", x["state"] == "idle" and d2.poll() is None, x)
    x = talk("seis", slow=True); V("press", slow=True); y = V(slow=True); V("finish", slow=True); z = V(); ok("envío automático: la cuenta espera a la transcripción", (x["state"], y["state"], z["state"]) == ("finishing", "finishing", "sending(3)"), (x, y, z))
    r = end(d2); x = V(); ok("envío automático: al acabar la cuenta envía una vez", r[0] == 2 and r[2].endswith("seis") and x["unsent"] == "" and cmd("dump")["s"]["d2"]["queued"] == 0, (r, x))
    p = hook("claude", "PermissionRequest", "d2", **BASH); cmd("ui"); cmd("show"); time.sleep(.3); V("press"); time.sleep(.4); x = V(); V("esc"); ok("dictar: con un permiso en pantalla va a otra sesión y no lo contesta", (x["state"], x["selected"], x["requests"]) == ("listening", "d1", 1) and p.poll() is None, x)
    end(hook("claude", "SessionEnd", "d1")); end(d1); cmd("ui"); V("press"); time.sleep(.4); x = V(); ok("dictar: si no hay sesión libre no escucha", (x["state"], x["on"], x["requests"]) == ("idle", False, 1), x); cmd("allow", "d2"); end(p)
    cmd("ui"); p = hook("claude", "PermissionRequest", "d3", tool_name="AskUserQuestion", tool_input=Q); time.sleep(.4); talk("verde", "d3"); time.sleep(1.2); x = V(sid="d3"); y = field("d3"); cmd("keys", "d3", text="\n")
    ok("dictar: en una pregunta rellena la respuesta, sin enviarla sola", (x["state"], x["requests"], y) == ("idle", 1, "verde") and dec(p)["updatedInput"]["answers"] == {"¿Color?": "verde"}, (x, y))
    cmd("ui", mode="panel", select="d2"); time.sleep(.3); V(auto=False); talk("hi", lang="en"); V("press"); time.sleep(.3); x = V(); V("esc", lang="es"); V(tongue="es"); V("press"); time.sleep(.3); y = V(); V("esc"); V(tongue="auto")
    ok("dictar: en automático empieza por el último idioma; elegido uno, solo ese", (x["first"], x["both"], y["first"], y["both"]) == ("en", True, "es", False), (x, y))
    QS = {"questions": [{"question": q, "options": [{"label": "a"}, {"label": "b"}]} for q in ("¿1?", "¿2?", "¿3?")]}
    ask = lambda: (cmd("ui"), hook("claude", "PermissionRequest", "d3", tool_name="AskUserQuestion", tool_input=QS), time.sleep(.5))[1]
    got = lambda p: dec(p)["updatedInput"]["answers"]
    p = ask(); cmd("pick", "d3", text="a"); x = cmd("move", "d3", by=-1)["at"]; y = cmd("pick", "d3", text="b")["at"]; cmd("pick", "d3", text="a"); z = p.poll(); cmd("pick", "d3", text="a")
    ok("preguntas: se puede volver y cambiar una respuesta", (x, y, z) == (0, 1, None) and got(p) == {"¿1?": "b", "¿2?": "a", "¿3?": "a"}, (x, y, z))
    p = ask(); cmd("move", "d3", by=-1); cmd("pick", "d3", text="a"); cmd("move", "d3"); x = cmd("move", "d3")["at"]; cmd("toggle"); cmd("show"); y = cmd("pick", "d3", text="b"); z = p.poll(); cmd("pick", "d3", text="a")
    ok("preguntas: no se envía con una saltada, y minimizar no pierde nada", (x, y["at"], y["requests"], z) == (2, 1, 1, None) and got(p) == {"¿1?": "a", "¿2?": "a", "¿3?": "b"}, (x, y, z))
    p = ask(); cmd("keys", "d3", text="uno"); cmd("move", "d3"); x = field("d3"); cmd("keys", "d3", text="dos"); cmd("move", "d3", by=-1); y = field("d3"); cmd("keys", "d3", text="\n"); z = field("d3"); cmd("move", "d3", by=-1); w = field("d3"); cmd("move", "d3"); time.sleep(.3); cmd("keys", "d3", text="\n"); time.sleep(.3); cmd("pick", "d3", text="a")
    ok("preguntas: cada una guarda lo que se escribió en ella", (x, y, z, w) == ("", "uno", "dos", "uno") and got(p) == {"¿1?": "uno", "¿2?": "dos", "¿3?": "a"}, (x, y, z, w))
    QS["questions"][0]["multiSelect"] = True; p = ask(); cmd("tick", "d3", text="a"); cmd("pick", "d3", text="a"); cmd("keys", "d3", text="uno\n"); time.sleep(.3); cmd("move", "d3", by=-1); time.sleep(.3); cmd("keys", "d3", text="X"); y = field("d3"); cmd("move", "d3", by=-1); cmd("tick", "d3", text="b"); cmd("move", "d3"); cmd("move", "d3"); cmd("pick", "d3", text="b")
    ok("preguntas: lo cambiado al volver vale aunque se salga con la flecha", got(p) == {"¿1?": "a, b", "¿2?": y, "¿3?": "b"} and y != "uno" and "X" in y, y)
    p = ask(); cmd("tick", "d3", text="a"); cmd("pick", "d3", text="a"); cmd("move", "d3", by=-1); cmd("tick", "d3", text="a"); cmd("move", "d3"); cmd("pick", "d3", text="a"); x = cmd("pick", "d3", text="b"); z = p.poll(); cmd("pick", "d3", text="b")
    ok("preguntas: quitar todas las casillas la deja sin contestar", (x["at"], x["requests"], z) == (0, 1, None) and got(p)["¿1?"] == "b", (x, z))
    V("press"); time.sleep(.3); V("deny"); x = V(); ok("dictar: sin permiso dice dónde darlo", x["state"] == "idle" and "Micrófono" in x["note"], x)
    for n in ("d2", "d3"): end(hook("claude", "SessionEnd", n))
    cmd("ui")
    open(H + "/codex/session_index.jsonl", "w").write('{"id":"c1","thread_name":"Mi hilo"}\n')
    p = hook("codex", "PermissionRequest", "c1", **BASH, permission_suggestions=[RULE]); ok("nombre de Codex", cmd("st", "c1")["name"] == "Mi hilo"); cmd("always", "c1"); ok("Codex: nunca envía campos que rechaza", dec(p) == {"behavior": "allow"})
    ok("Codex: Stop no espera", end(hook("codex", "Stop", "c1", last_assistant_message="ok")) == (0, "", "") and cmd("st", "c1")["st"] == "done")
    md = lambda t: cmd("md", text=t)["blocks"]
    for n, t, w in [("títulos y párrafos", "# A #\nuno\ndos\n\n#no", ['heading(1, "A")', 'para("uno\\ndos")', 'para("#no")']),
                    ("listas anidadas", "- a\n  sigue\n  1. b\n- [x] c", ['item(depth: 0, marker: "•", text: "a\\nsigue")', 'item(depth: 1, marker: "1.", text: "b")', 'item(depth: 0, marker: "■", text: "c")']),
                    ("código sin interpretar ni cerrar", "```py\n# no *es* título\n  x | y", ['code("# no *es* título\\n  x | y")']),
                    ("tabla con | escapado y en código", "| a | b |\n|:--|--:|\n| `x|y` | 1\\|2 |\n| z |", ['table(["a", "b"], [["`x|y`", "1|2"], ["z", ""]])']),
                    ("no confunde texto con tabla ni regla", "a | b\n- - x", ['para("a | b")', 'item(depth: 0, marker: "•", text: "- x")']),
                    ("cita y separador", "> **a**\n> - b\n\n---", ['quote', 'rule']), ("vacío", "", [])]:
        g = [x.replace("PingCore.Block.", "") for x in md(t)]; ok("markdown: " + n, len(g) == len(w) and all(a.startswith(b) for a, b in zip(g, w)), g)
    t = time.time(); md("- **a** `b` | c\n" * 1500); ok("markdown largo, rápido", time.time() - t < 1, time.time() - t)
    for i, d, e in [("p1", "/a/web", "Stop"), ("p2", "/b/web", "Stop"), ("p3", "/a/api/.claude/worktrees/w1/src", "Stop"), ("p4", "/a/api", "UserPromptSubmit"), ("p5", "/z/zz", "PermissionRequest")]:
        p = hook("claude", e, i, **{**BASH, "cwd": d})
    g = [x for x in cmd("projects")["p"] if any(i.startswith("p") for i in x["ids"])]
    ok("por proyecto: esperas primero, worktrees juntos, nombres sin repetir", [(x["name"], x["ids"]) for x in g] == [("zz", ["p5"]), ("a/api", ["p3", "p4"]), ("a/web", ["p1"]), ("b/web", ["p2"])], g)
    for i in ("p1", "p2", "p3", "p4", "p5"): end(hook("claude", "SessionEnd", i))
    W = os.path.realpath(H) + "/pro yecto"; os.makedirs(W); end(hook("claude", "UserPromptSubmit", "t1", prompt="x", cwd=W))
    def tt(f, n=6):
        t = time.time()
        while time.time() < t + n:
            x = cmd("termtext", "t1")
            if f(x): return x
            time.sleep(.1)
        return x
    cmd("term", "t1", text="pwd; echo s=$((40+2)) $TERM; tty\r"); x = tt(lambda x: "/dev/ttys" in x["text"]); ok("terminal real en la carpeta del proyecto", W in x["text"].replace("\n", "") and "s=42 xterm-256color" in x["text"] and "/dev/ttys" in x["text"], x)
    cmd("term", "t1", text="sleep 30\r"); ok("sabe si hay algo en marcha", tt(lambda x: x["busy"])["busy"]); end(hook("claude", "SessionEnd", "t1")); ok("no mata una terminal ocupada al cerrar la sesión", cmd("termtext", "t1")["count"] == 1)
    end(hook("claude", "UserPromptSubmit", "t1", prompt="x", cwd=W)); cmd("term", "t1", text="\x03"); x = tt(lambda x: not x["busy"]); end(hook("claude", "SessionEnd", "t1")); time.sleep(1)
    ok("retira la terminal parada", cmd("termtext", "t1")["count"] == 0 and subprocess.run(["ps", "-p", str(x["pid"])], capture_output=True).returncode != 0, x)
    T = W + "/.claude/worktrees/rama"; os.makedirs(T); reg2 = lambda d: open(H + "/claude/sessions/9.json", "w").write(json.dumps({"pid": os.getpid(), "sessionId": "t2", "cwd": d, "kind": "interactive", "status": "idle"}))
    reg2(T); cmd("sync"); end(hook("claude", "UserPromptSubmit", "t2", prompt="x", cwd=T + "/sub")); ok("cabecera: abre en el worktree de la sesión", cmd("projterm", "t2")["cwd"] == T, cmd("projterm", "t2"))
    pid = cmd("termtext", "t2")["pid"]; d = subprocess.run(["lsof", "-a", "-p", str(pid), "-d", "cwd", "-Fn"], capture_output=True, text=True).stdout
    ok("mismo espacio de trabajo que la sesión de Claude", d.strip().endswith("n" + T), d)
    os.remove(H + "/claude/sessions/9.json"); end(hook("claude", "SessionEnd", "t2"))
    end(hook("claude", "UserPromptSubmit", "t3", prompt="x", cwd="/no/existe")); cmd("term", "t3", text=""); ok("avisa si la carpeta no existe", "no existe" in cmd("termtext", "t3")["text"]); end(hook("claude", "SessionEnd", "t3"))
    G = os.path.realpath(H) + "/repo"; X = os.path.realpath(H) + "/otra parte/arreglo-login"; os.makedirs(G + "/sub")
    git = lambda *a, d=G: subprocess.run(["git", "-c", "user.name=t", "-c", "user.email=t@t", *a], cwd=d, check=True, capture_output=True)
    git("init", "-b", "main"); git("commit", "--allow-empty", "-m", "x"); git("worktree", "add", "-b", "fix/login", X)
    w = lambda i: [cmd("st", i)[k] for k in ("tree", "branch", "project")]
    end(hook("claude", "UserPromptSubmit", "g1", prompt="x", cwd=G)); end(hook("claude", "UserPromptSubmit", "g2", prompt="x", cwd=X)); ok("worktree: principal", w("g1") == ["principal", "main", G], w("g1"))
    ok("worktree fuera del repo: nombre, rama y mismo proyecto", w("g2") == ["arreglo-login", "fix/login", G], w("g2"))
    end(hook("claude", "PostToolUse", "g1", tool_name="Bash", tool_input={}, cwd=X, agent_id="sub")); ok("un subagente no cambia el worktree de la sesión", w("g1")[0] == "principal")
    end(hook("claude", "PostToolUse", "g1", tool_name="EnterWorktree", tool_input={}, cwd=X)); ok("cambia de worktree a mitad de sesión", w("g1") == ["arreglo-login", "fix/login", G], w("g1"))
    git("checkout", "-b", "otra", d=X); end(hook("claude", "Stop", "g1", cwd=X), .3); ok("cambia de rama", w("g1")[1] == "otra", w("g1")); ok("fuera de git: no inventa worktree", cmd("st", "t1")["tree"] == "")
    for i in ("g1", "g2"): end(hook("claude", "SessionEnd", i))
    N = W + "/nueva"; os.makedirs(N)
    def nt(f, n=8, **k):
        t = time.time()
        while time.time() < t + n:
            x = cmd("startterm", cwd=N, **k)
            if f(x): break
            time.sleep(.1)
        return x
    raro = "di \"hola\" y 'adiós' $(touch pwned) `id`; rm\n--segunda"
    ok("sesión nueva: abre su terminal", cmd("start", cwd=N, text=raro, plan=True) == {"error": "", "project": N}); nt(lambda x: os.path.exists(N + "/args.json"))
    a = json.load(open(N + "/args.json")); ok("sesión nueva: carpeta, modo plan y prompt intactos", a == {"cwd": N, "args": ["--permission-mode", "plan", "--", raro]} and not os.path.exists(N + "/pwned"), a)
    cmd("sync"); ok("aparece en el panel", cmd("st", "n1")["name"] == "Nueva"); ok("ir allí lleva a su terminal", cmd("open", "n1")["project"] == N)
    KEYS = H + "/tecleado"; keys = lambda: open(KEYS, "rb").read().replace(b"\r", b"\n") if os.path.exists(KEYS) else b""
    pasted = lambda t: b"\x1b[200~" + t.encode() + b"\x1b[201~\n"
    def kt(w, n=3):
        t = time.time()
        while time.time() < t + n and keys() != w: time.sleep(.05)
        return keys() == w
    w = hook("claude", "Stop", "n1", cwd=N); x = cmd("send", "n1", text="sí, ñ\ndos\x1b[201~\x03"); ok("terminal de Ping: escribe el mensaje y pulsa Intro", kt(pasted("sí, ñ\ndos[201~")) and x["st"] == "run", (keys(), x)); ok("terminal de Ping: no usa el hook", w.poll() is None)
    end(hook("claude", "UserPromptSubmit", "n1", prompt="sí", cwd=N)); ok("terminal de Ping: al llegar libera la espera", end(w) == (0, "", ""))
    os.remove(KEYS); p = hook("claude", "PermissionRequest", "n1", **{**BASH, "cwd": N}); x = cmd("send", "n1", text="luego"); time.sleep(.6); ok("terminal de Ping: con un permiso en pantalla no teclea nada", keys() == b"" and "En cola" in x["notice"], (keys(), x)); cmd("deny", "n1"); end(p)
    w = hook("claude", "Stop", "n1", cwd=N); ok("terminal de Ping: lo escribe al terminar", kt(pasted("luego")) and w.poll() is None, keys()); t = time.time()
    while time.time() < t + 9 and not (x := cmd("st", "n1"))["notice"]: time.sleep(.1)
    ok("terminal de Ping: avisa si Claude no lo confirma", "no lo ha confirmado" in x["notice"] and x["st"] == "done", x)
    end(hook("claude", "UserPromptSubmit", "n1", prompt="x", cwd=N)); end(w); w = hook("claude", "Stop", "n1", cwd=N); os.remove(KEYS); cp = json.load(open(H + "/claude/sessions/7.json"))["pid"]
    os.kill(cp, signal.SIGSTOP); nt(lambda x: "topped" in x["text"] or "uspended" in x["text"], 3); x = cmd("send", "n1", text="echo PELIGRO"); os.kill(cp, signal.SIGCONT); time.sleep(.6)
    ok("terminal de Ping: con Claude suspendido no escribe en el shell", "Sin enviar" in x["notice"] and "PELIGRO" not in cmd("startterm", cwd=N)["text"] and keys() == b"", (x, keys()))
    end(hook("claude", "UserPromptSubmit", "n1", prompt="x", cwd=N)); end(w)
    os.remove(H + "/claude/sessions/7.json"); cmd("startterm", cwd=N, text="\x03"); x = nt(lambda x: not x["busy"]); cmd("startterm", cwd=N, text="echo v=$((40+3))\r"); x = nt(lambda x: "v=43" in x["text"]); ok("al salir de Claude queda la terminal", "v=43" in x["text"], x)
    cmd("startterm", cwd=N, close=True); os.remove(N + "/args.json"); cmd("start", cwd=N, text="x", free=True); nt(lambda x: os.path.exists(N + "/args.json")); ok("sesión nueva sin restricciones", json.load(open(N + "/args.json"))["args"] == ["--permission-mode", "bypassPermissions", "--", "x"]); cmd("startterm", cwd=N, close=True)
    if os.path.exists(H + "/claude/sessions/7.json"): os.remove(H + "/claude/sessions/7.json")
    U = "vscode://anthropic.claude-code/open"; cmd("jumps"); cmd("start", cwd=N, text="a & b"); time.sleep(.6); x = cmd("jumps")
    ok("sesión nueva en VS Code: espera a la ventana de esa carpeta", x["log"] == [N] and x["opening"] == N and cmd("startterm", cwd=N)["text"] == "", x)
    os.makedirs(H + "/claude/ide"); lock = lambda d: open(H + "/claude/ide/1.lock", "w").write(json.dumps({"pid": os.getpid(), "workspaceFolders": [d], "ideName": "Visual Studio Code"}))
    lock(W); time.sleep(.6); ok("no la crea en otra carpeta", cmd("jumps")["log"] == []); lock(N); time.sleep(.6); x = cmd("jumps")
    ok("envía el enlace al estar lista, con el prompt, y espera a ver la sesión", x["log"] == [N, U + "?prompt=a%20%26%20b"] and x["opening"] == N, x)
    vs = lambda i, d=N: json.dump({"pid": os.getpid(), "sessionId": i, "cwd": d, "kind": "interactive", "entrypoint": "claude-vscode", "status": "idle", "statusUpdatedAt": time.time() * 1000}, open(H + "/claude/sessions/" + i + ".json", "w"))
    vs("w0", W); time.sleep(.6); ok("una sesión en otra carpeta no cuenta", cmd("jumps")["opening"] == N); vs("w1"); time.sleep(.6); x = cmd("jumps"); ok("creada: la ve en su carpeta", x["opening"] == x["note"] == x["creating"] == "", x)
    cmd("start", cwd=N); x = cmd("jumps"); ok("sesión nueva en VS Code sin prompt", x["log"] == [N, U], x)
    time.sleep(3.6); x = cmd("jumps"); ok("avisa si la sesión no aparece; las que ya había no cuentan", x["log"] == [] and "acéptalo" in x["note"] and x["creating"] == N and x["opening"] == "", x)
    for i in ("w0", "w1"): os.remove(H + "/claude/sessions/" + i + ".json")
    os.remove(H + "/claude/ide/1.lock"); cmd("start", cwd=N, text="x"); time.sleep(4); x = cmd("jumps"); ok("avisa si VS Code no responde", x["log"] == [N] and "reintenta" in x["note"] and x["creating"] == N, x)
    json.dump({"pid": os.getpid(), "sessionId": "v1", "cwd": N, "kind": "interactive", "entrypoint": "claude-vscode", "status": "idle", "statusUpdatedAt": time.time() * 1000}, open(H + "/claude/sessions/8.json", "w"))
    w = hook("claude", "Stop", "v1", cwd=N); cmd("jumps"); x = cmd("send", "v1", text="a & b"); j = cmd("jumps")["log"]; ok("VS Code: copia el texto y abre esa sesión, sin usar el hook", j == ["copia:a & b", N, U + "?session=v1"] and w.poll() is None and "⌘V" in x["notice"], (j, x))
    end(hook("claude", "UserPromptSubmit", "v1", prompt="x", cwd=N)); end(w); x = cmd("send", "v1", text="c"); ok("VS Code: también con la sesión ocupada", cmd("jumps")["log"][0] == "copia:c" and x["st"] == "run", x); os.remove(H + "/claude/sessions/8.json"); end(hook("claude", "SessionEnd", "v1"))
    ok("sesión nueva: avisa si no hay carpeta", "no existe" in cmd("start", cwd="/no/existe", text="x")["error"])
    reg = lambda st, dt=0, pid=os.getpid(): open(H + "/claude/sessions/1.json", "w").write(json.dumps({"pid": pid, "sessionId": "r1", "cwd": "/x/web", "name": "Registrada", "kind": "interactive", "entrypoint": "cli", "status": st, "statusUpdatedAt": (time.time() + dt) * 1000}))
    reg("busy"); x = cmd("sync", "r1"); ok("descubre sesiones ya abiertas", (x["st"], x["name"]) == ("run", "Registrada"), x)
    reg("idle", 5); ok("detecta el fin sin hooks", cmd("sync", "r1")["st"] == "done")
    ok("sin conexión: lo dice", "no está conectada" in cmd("send", "r1", text="hola")["notice"])
    def fake(i, code, off=0):   # proceso registrado como sesión de Claude; `off` falsea su hora de arranque
        p = subprocess.Popen([sys.executable, "-c", code], stdout=-1); p.stdout.readline()
        t = subprocess.run(["ps", "-o", "lstart=", "-p", str(p.pid)], env={"TZ": "UTC", "LC_ALL": "C", "PATH": os.environ["PATH"]}, capture_output=True, text=True).stdout.strip()
        if off: t = time.strftime("%a %b %d %H:%M:%S %Y", time.gmtime(time.time() - off))
        json.dump({"pid": p.pid, "sessionId": i, "cwd": "/x/web", "kind": "interactive", "entrypoint": "cli", "status": "idle", "procStart": t, "statusUpdatedAt": time.time() * 1000}, open(H + "/claude/sessions/" + i + ".json", "w")); return p
    def gone(p, t):
        try: return p.wait(t)
        except subprocess.TimeoutExpired: return None
    LIVE = "import time; print(1, flush=True); time.sleep(60)"; HARD = "import signal; signal.signal(signal.SIGTERM, signal.SIG_IGN); " + LIVE
    a, b, c, d = fake("k1", LIVE), fake("k2", HARD), fake("k3", LIVE, 3600), fake("k4", LIVE)
    try:
        cmd("sync"); cmd("stop", "k1"); x = cmd("stop", "k2"); y = cmd("stop", "k3")
        ok("terminar: cierra la sesión elegida", gone(a, 3) == -signal.SIGTERM); ok("terminar: la quita de la lista", cmd("sync", "k1")["st"] == "none")
        ok("terminar: no toca un proceso que no es el de la sesión", c.poll() is None and "No se ha podido" in y["notice"], y)
        ok("terminar: fuerza al que no responde", b.poll() is None and "Terminando" in x["notice"] and gone(b, 8) == -signal.SIGKILL, x); ok("terminar: las demás siguen", d.poll() is None)
        w = hook("codex", "UserPromptSubmit", "k5", prompt="x"); end(w); ok("terminar: Codex no se toca", cmd("stop", "k5")["st"] == "run"); end(hook("codex", "SessionEnd", "k5"))
    finally:
        for p in (a, b, c, d): p.kill(); p.wait()
        for i in "1234": os.remove(H + f"/claude/sessions/k{i}.json")
    dead = subprocess.Popen(["true"]); dead.wait(); reg("idle", 5, dead.pid); os.remove(H + "/claude/sessions/1.json"); open(H + "/claude/sessions/2.json", "w").write("{roto"); ok("registro roto: no falla", cmd("sync", "c1")["st"] == "done")
    # Tamaño: arrastrar un borde cambia el tamaño; desde cualquier otro punto, mueve la ventana.
    def drag(frm, by, **k): cmd("drag", **{"from": frm, "by": by}, **k); time.sleep(.45); return cmd("drag")
    near = lambda a, b: abs(a - b) <= 1
    cmd("ui", mode="panel", vertical=True); time.sleep(.4); cmd("drag", reset=True); time.sleep(.3); f = cmd("drag"); W0 = f["w"]
    f = drag([150, 15], [-9000, 9000]); f = drag([150, 15], [f["screen"][0] / 2, -200]); ok("tamaño: arrastrar por dentro solo mueve", f["w"] == W0 and f["size"] == [0, 0], f)   # al centro, con sitio a los lados
    for g, at in {"derecha": ([-2, 60], [1, 0]), "izquierda": ([2, 60], [-1, 0]), "abajo": ([150, 2], [0, -1]), "arriba": ([150, -2], [0, 1]), "esquina ↗": ([-3, -3], [1, 1]), "esquina ↙": ([3, 3], [-1, -1]), "esquina ↖": ([3, -3], [-1, 1]), "esquina ↘": ([-3, 3], [1, -1])}.items():
        cmd("drag", reset=True); time.sleep(.3); a = cmd("drag"); (fx, fy), (x, y) = at
        b0 = drag([fx, fy], [x * 40, y * 30] if a["h"] >= 220 else [x * 40, y * (250 - a["h"])]); dy = 30 if a["h"] >= 220 else 250 - a["h"]
        ok("tamaño: " + g, near(b0["w"], a["w"] + abs(x) * 40) and near(b0["h"], a["h"] + abs(y) * dy) and (near(b0["l"], a["l"]) if x >= 0 else near(b0["r"], a["r"])) and (near(b0["t"], a["t"]) if y <= 0 else near(b0["b"], a["b"])), (a, b0))
    f = drag([-3, 3], [-5000, 5000]); ok("tamaño: mínimo", (f["w"], f["h"]) == (320, 220), f)
    a = f; f = drag([-3, 3], [9000, -9000]); ok("tamaño: máximo, hasta el borde de la pantalla", f["w"] > 320 and f["h"] > 220 and near(f["l"], a["l"]) and near(f["t"], a["t"]) and f["w"] <= f["screen"][0] and f["h"] <= f["screen"][1], f)
    f = drag([-3, 3], [-5000, 5000]); tall = drag([-3, 3], [100, -180])["size"]; cmd("drag", vertical=False); time.sleep(.4); f = cmd("drag"); ok("tamaño: cada orientación guarda el suyo", tall == [420, 400] and f["size"] == [0, 0], (tall, f))
    f = drag([-2, 50], [-3000, 0]); ok("tamaño: la lista horizontal solo cambia de ancho", f["size"] == [560, 0] and f["h"] == 112, f); cmd("drag", reset=True); cmd("drag", vertical=True); time.sleep(.4)
    f = cmd("drag"); ok("tamaño: al volver a vertical sigue el suyo", [f["w"], f["h"]] == tall, f)
    p = hook("claude", "PermissionRequest", "g1", **BASH); cmd("ui", vertical=True); cmd("show"); time.sleep(.6); f = cmd("drag"); ok("tamaño: un permiso corto usa el ancho y no deja hueco", f["mode"] == "card" and f["w"] == 420 and f["h"] < 400, f)
    g = drag([150, 2], [0, -60]); ok("tamaño: estirar lo que ya cabe no cambia nada", g["h"] == f["h"] and g["size"] == tall, g); cmd("allow", "g1"); end(p)
    cmd("ui", mode="panel"); time.sleep(.4); cmd("drag", reset=True); time.sleep(.3); f = cmd("drag"); ok("tamaño: automático", f["size"] == [0, 0] and f["w"] == W0, f)
    cmd("ui", vertical=False); time.sleep(.4); a = cmd("drag"); f = drag([-3, 3], [112, -28]); ok("pastilla: la esquina la escala, con sus proporciones", f["pill"] == 2 and near(f["w"], 2 * a["w"]) and near(f["h"], 2 * a["h"]) and f["mode"] == "min", (a, f))
    f = drag([-3, 3], [3000, -3000]); g = drag([-3, 3], [-3000, 3000]); ok("pastilla: entre 0,8 y 2,5", (f["pill"], g["pill"]) == (2.5, .8), (f, g)); cmd("drag", reset=True); time.sleep(.3)
    f = drag([-3, 3], [0, 0]); ok("pastilla: un clic en la esquina sigue abriendo", f["pill"] == 1 and f["mode"] == "panel", f); cmd("ui")
    # La nube: el trabajo viaja en una rama, y la carpeta del usuario no cambia.
    NG = os.path.realpath(H) + "/nube repo"; BARE = H + "/github.git"; LOG = H + "/nube.jsonl"; os.makedirs(NG + "/sub")
    g = lambda *a, d=NG: subprocess.run(["git", "-c", "user.name=t", "-c", "user.email=t@t", *a], cwd=d, check=True, capture_output=True, text=True).stdout.strip()
    subprocess.run(["git", "init", "-q", "--bare", BARE], check=True); g("init", "-q", "-b", "main"); put = lambda f, t: open(NG + "/" + f, "w").write(t)
    calls = lambda k=None: [x for x in map(json.loads, open(LOG)) if k in (None, x["do"])] if os.path.exists(LOG) else []
    refs = lambda: g("for-each-ref", "--format=%(refname:short)", d=BARE).split()
    def cloud(do, sid="c9", **k): return cmd("cloud", sid, do=do, **k)
    def until(f, sid="c9", n=12):
        t = time.time()
        while time.time() < t + n:
            x = cloud("", sid)
            if f(x): break
            time.sleep(.1)
        return x
    def checked(sid="c9"): cloud("check", sid); return until(lambda x: x["step"] != "checking", sid)
    idle = lambda sid, d: (end(hook("claude", "UserPromptSubmit", sid, prompt="Arreglar el menú", cwd=d)), hook("claude", "Stop", sid, cwd=d))[1]
    FREE = H + "/suelta"; os.makedirs(FREE); w0 = idle("c8", FREE); x = checked("c8"); ok("nube: fuera de git no envía y lo dice", "no es un repositorio" in x["step"] and not calls(), x); cloud("cancel")
    w1 = idle("c9", NG); x = checked(); ok("nube: sin commits no envía y lo dice", "ningún commit" in x["step"], x)
    put("a.txt", "uno\n"); put("b ñ.txt", "b\n"); put(".gitignore", "secreto\n"); g("add", "."); g("commit", "-qm", "1"); x = checked(); ok("nube: sin GitHub no envía y lo dice", "GitHub" in x["step"] and not calls(), x)
    g("config", "user.name", "t"); g("config", "user.email", "t@t"); g("remote", "add", "origin", "https://github.com/t/repo.git"); g("config", "url." + BARE + ".insteadOf", "https://github.com/t/repo.git"); g("push", "-q", "-u", "origin", "main")
    x = checked(); ok("nube: repo limpio, nada nuevo", (x["step"], x["changed"], x["untracked"], x["ahead"], x["repo"], x["open"]) == ("ready", [], [], 0, "t/repo", "no"), x)
    open(H + "/publico", "w").close(); ok("nube: avisa si el repo es público", checked()["open"] == "si"); os.remove(H + "/publico")
    put("c.txt", "c\n"); g("add", "."); g("commit", "-qm", "2"); put("a.txt", "dos\n"); os.remove(NG + "/b ñ.txt"); put("d.txt", "d\n"); g("add", "d.txt"); put("nuevo sí.txt", "n\n"); put("sub/no.txt", "x\n"); put("secreto", "s\n")
    snap = lambda: (g("status", "--porcelain", "-uall"), subprocess.run(["shasum", NG + "/.git/index"], capture_output=True, text=True).stdout, g("rev-parse", "HEAD"), g("branch", "--show-current"), g("stash", "list")); before = snap()
    x = checked(); ok("nube: enseña lo que sale y lo que se queda", x["changed"] == ["a.txt", "b ñ.txt", "d.txt"] and x["untracked"] == ["nuevo sí.txt", "sub/no.txt"] and x["ahead"] == 1, x)
    time.sleep(.5); ok("nube: sin aceptar no sale nada", not calls() and refs() == ["main"], (calls(), refs()))
    open(H + "/falla-p", "w").close(); cloud("ship"); x = until(lambda x: "failed" in x["step"]); ok("nube: si falla el resumen no sube nada", "sin saldo" in x["step"] and refs() == ["main"] and not calls("--cloud") and snap() == before and x["away"] == [], x); os.remove(H + "/falla-p")
    open(BARE + "/hooks/pre-receive", "w").write("#!/bin/sh\nexit 1\n"); os.chmod(BARE + "/hooks/pre-receive", 0o755); checked(); cloud("ship"); x = until(lambda x: "failed" in x["step"])
    ok("nube: si GitHub rechaza la rama no crea la sesión", "GitHub no ha aceptado" in x["step"] and not calls("--cloud") and snap() == before and cmd("st", "c9")["st"] == "done", x); os.remove(BARE + "/hooks/pre-receive")
    os.remove(LOG); checked(); cloud("tick", text="nuevo sí.txt"); cloud("ship2"); t = time.time(); end(hook("claude", "UserPromptSubmit", "otra", prompt="x")); ok("nube: mientras envía, Ping responde", time.time() - t < 1 and cmd("st", "otra")["st"] == "run", time.time() - t)
    x = until(lambda x: x["away"]); a = (x["away"] or [{}])[0]; c = calls("--cloud"); time.sleep(.5)
    ok("nube: dos clics crean una sola sesión", len(calls("--cloud")) == len(calls("-p")) == 1 and len(cloud("")["away"]) == 1, calls()); ok("nube: apunta la sesión creada", a.get("id") == "session_01Prueba99" and a["url"] == "https://claude.ai/code/session_01Prueba99" and a["branch"].startswith("ping/arreglar-el-menu-") and "Sigue en la nube" in x["notice"], x)
    b = a["branch"]; ok("nube: la rama lleva lo enseñado y nada más", g("diff", "--name-status", "--no-renames", "main", b, d=BARE).split("\n") == ["M\ta.txt", 'D\t"b \\303\\261.txt"', "A\td.txt", 'A\t"nuevo s\\303\\255.txt"'] or set(g("-c", "core.quotepath=off", "diff", "--name-only", "--no-renames", "main", b, d=BARE).split("\n")) == {"a.txt", "b ñ.txt", "c.txt", "d.txt", "nuevo sí.txt"}, g("-c", "core.quotepath=off", "diff", "--name-status", "main", b, d=BARE))
    ok("nube: la carpeta, el índice y la rama siguen igual", snap() == before, (before, snap())); ok("nube: no toca main", g("rev-parse", "main", d=BARE) == g("rev-parse", "HEAD~1"))
    p = c[0]["args"][1]; ok("nube: se crea en la carpeta de la rama y sin paquete", c[0]["cwd"] == os.path.realpath(a["tree"]) and c[0]["bundle"] is None and g("branch", "--show-current", d=a["tree"]) == b, c)
    ok("nube: el prompt lleva el resumen, la rama y lo que se queda", "TRASPASO de prueba" in p and b in p and "https://github.com/t/repo" in p and "sub/no.txt" in p and "nuevo sí.txt" not in p, p)
    q = calls("-p")[0]; ok("nube: el resumen no toca la conversación", all(f in q["args"] for f in ("--fork-session", "--no-session-persistence")) and q["args"][-2:] == ["--tools", ""] and "handoff" in q["in"], q)
    ok("nube: sale en su proyecto", {"id": NG, "away": 1} in cloud("")["groups"], cloud("")["groups"])
    end(hook("claude", "UserPromptSubmit", "c9", prompt="x", cwd=NG)); x = cloud("check"); ok("nube: trabajando no se envía y lo dice", x["step"] == "" and "Espera" in x["notice"], x); w2 = hook("claude", "PermissionRequest", "c9", **{**BASH, "cwd": NG}); x = cloud("check"); ok("nube: con un permiso pendiente tampoco", x["step"] == "" and len(calls("-p")) == 1, x); cmd("deny", "c9"); end(w2)
    end(hook("claude", "SessionEnd", "c9")); ok("nube: sigue en la lista al cerrar la sesión local", len(cloud("")["away"]) == 1)
    A.terminate(); A.wait(); A = app(); x = cloud(""); ok("nube: sigue en la lista al reiniciar Ping", [(i["id"], i["url"]) for i in x["away"]] == [(a["id"], a["url"])], x)
    K = H + "/clon"; subprocess.run(["git", "clone", "-q", "-b", b, BARE, K], check=True, capture_output=True); open(K + "/nube.txt", "w").write("hecho\n"); g("add", ".", d=K); g("commit", "-qm", "nube", d=K); g("push", "-q", d=K)
    cloud("back", a["id"]); t = time.time()
    while time.time() < t + 8 and not calls("--teleport"): time.sleep(.1)
    c = calls("--teleport"); ok("nube: traer abre la conversación en la carpeta de la rama", [(i["args"], i["cwd"]) for i in c] == [(["--teleport", a["id"]], os.path.realpath(a["tree"]))], c); ok("nube: traer descarga lo hecho allí sin tocar tu carpeta", os.path.exists(a["tree"] + "/nube.txt") and snap() == before)
    cmd("startterm", cwd=a["tree"], close=True); g("push", "-q", "origin", "--delete", b); cloud("back", a["id"]); x = until(lambda x: x["away"][0]["note"] not in ("", "Trayendo…")); ok("nube: si no se puede traer, lo dice y no la pierde", "No se ha podido traer" in x["away"][0]["note"] and len(calls("--teleport")) == 1, x)
    x = cloud("forget", a["id"]); ok("nube: quitar de la lista no borra la carpeta", x["away"] == [] and os.path.exists(a["tree"] + "/nube.txt"), x)
    w3 = idle("c9", NG); open(H + "/falla--cloud", "w").close(); checked(); cloud("ship"); x = until(lambda x: "No se ha creado" in x["notice"], n=20); ok("nube: si Claude no la crea, lo dice y enseña su terminal", x["away"] == [] and "nube apagada" in cmd("startterm", cwd=x["project"])["text"] and snap() == before, x); cmd("startterm", cwd=x["project"], close=True)
    for i in ("c8", "c9", "otra"): end(hook("claude", "SessionEnd", i))
    for w in (w0, w1, w3): end(w)
    p = hook("claude", "PermissionRequest", "z", **BASH); big = hook("claude", "PermissionRequest", "big", tool_name="Bash", tool_input={"command": "x" * 3_000_000}); t = time.time()
    while cmd("st")["all"] < 2 and time.time() < t + 8: time.sleep(.05)
    t1 = time.time() - t; cmd("st"); ok(f"petición de 3 MB (llega en {t1:.1f} s)", len(cmd("st", "big")["body"]) == 3_000_000)
    end(hook("claude", "PostToolUse", "z", **BASH)); t = time.time(); cmd("st"); ok("mostrarla no bloquea el panel", time.time() - t < 1, time.time() - t)
    p = hook("claude", "PermissionRequest", "z", **BASH)
    s = subprocess.run([B + "Ping"], env=ENV, capture_output=True, text=True, timeout=10); ok("segunda copia se cierra", "ya está abierto" in s.stdout)
    A.send_signal(signal.SIGKILL); ok("Ping muere con peticiones: el agente sigue", end(p) == (0, "", "") and end(big) == (0, "", ""))
    A.wait(); A = app(); ok("arranca tras un cierre brusco", cmd("st", "nada")["all"] == 0)
    p = hook("claude", "PermissionRequest", "q", **BASH)
    try: cmd("quit")
    except (RuntimeError, OSError): pass
    try: code = A.wait(5)
    except subprocess.TimeoutExpired: code = None
    ok("salir: termina con 0, así macOS no lo reabre", code == 0, code); ok("salir: el permiso pendiente vuelve al agente", end(p) == (0, "", ""))
    ok("cerrado: ya no escucha ni frena a los agentes", all(end(hook("claude", e, "q", **BASH)) == (0, "", "") for e in ("UserPromptSubmit", "PostToolUse", "PermissionRequest")))
    os.remove(H + "/ping.sock") if os.path.exists(H + "/ping.sock") else None
    q = subprocess.run([sys.executable, "-c", "import subprocess, sys; print(subprocess.Popen([sys.argv[1]], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL).pid)", B + "Ping"], env=ENV, capture_output=True, text=True); orphan = int(q.stdout); time.sleep(3)
    try: os.kill(orphan, 0); os.kill(orphan, signal.SIGKILL); alive = True
    except ProcessLookupError: alive = False
    ok("pruebas interrumpidas: su Ping se cierra solo", not alive)
finally: A.kill()
print("\n" + ("TODO BIEN" if not bad else f"{bad} fallos")); sys.exit(bool(bad))
