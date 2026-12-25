from claude_drive import *
R = f"nat2-{int(time.time())}"; c = C(R)
try:
    c.say("Run exactly this bash command and nothing else: touch probe_nat2.txt")
    n = c.until(isperm, 40); h = c.hook(lambda r: r.get("mode") == "perm"); time.sleep(.5)
    al = lambda: subprocess.run(["ps", "-o", "stat=", "-p", str(h["pid"])], capture_output=True, text=True).stdout.strip()
    print("before", al()); t = time.time()
    c.send({"type": "control_response", "response": {"subtype": "success", "request_id": n["request_id"], "response": {"behavior": "allow", "updatedInput": n["request"]["input"]}}})
    for i in range(6): time.sleep(.5); print(round(time.time() - t, 1), al() or "gone", end=" | ")
    c.until(isres, 20)
    print("\nevents after:", [(round(r["t"] - t, 2), r.get("ev", {}).get("hook_event_name") or list(r)[2:]) for r in log(R) if r["t"] > t])
finally: c.p.kill()
