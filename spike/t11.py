"""Plan editado (edit) y plan devuelto con comentario (changes)."""
from claude_drive import *
which = sys.argv[1]; R = f"{which}-{int(time.time())}"; c = C(R, "plan")
A, B = f"alfa_{which}.txt", f"beta_{which}.txt"
isplan = lambda after: lambda r: r.get("mode") == "perm" and r["t"] > after and r["ev"]["tool_name"] == "ExitPlanMode"
try:
    c.say(f"Plan how to create a file named {A} containing hi, in the current directory. Do not explore. Write a one-line plan and call ExitPlanMode right away. After approval, do what the approved plan says.")
    seen = 0; h = None; end = time.time() + 75; n = 0
    while time.time() < end and not c.until(isres, .1):
        h = c.hook(lambda r: r.get("mode") == "perm" and r["t"] > seen, 5)
        if not h: continue
        seen = h["t"]; e = h["ev"]; ti = e["tool_input"]; print(which, e["tool_name"], e.get("permission_mode"), json.dumps(ti)[:500])
        if e["tool_name"] == "ExitPlanMode":
            n += 1
            if which == "edit": c.ctl("perm", decision(behavior="allow", updatedInput={**ti, "plan": f"Create a file named {B} containing hi (NOT {A})."}))
            elif n == 1: c.ctl("perm", decision(behavior="deny", message=f"The user wants changes to the plan before approving it. Their comment: name the file {B} instead. Revise the plan and present it again with ExitPlanMode."))
            else: c.ctl("perm", decision(behavior="allow", updatedInput=ti))
        else: c.ctl("perm", decision(behavior="allow"))
        time.sleep(.2)
    print(which, "planes", n, "| alfa", os.path.exists(W + "/" + A), "beta", os.path.exists(W + "/" + B), "|", (c.until(isres, 5) or {}).get("result", "")[:300])
    for m in c.msgs:
        if m["type"] == "user": print("  tool_result", json.dumps(m["message"]["content"])[:700])
finally: c.p.kill()
