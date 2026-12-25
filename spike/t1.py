from claude_drive import *
R = "t1-" + str(int(time.time())); c = C(R)
c.say("Run exactly this bash command and nothing else: touch probe_one.txt")
n = c.until(isperm, 60); h = c.hook(lambda r: r.get("mode") == "perm", 5)
print("native dialog while hook pending:", bool(n), "| hook fired:", bool(h))
if h: c.ctl("perm", decision(behavior="allow"))
print("result:", bool(c.until(isres, 40)), "file:", os.path.exists(W + "/probe_one.txt"))
k = len(c.msgs); time.sleep(4); c.ctl("prompt", "The user sent this message from the Ping panel: reply with only the word PINGPONG")
print("rewake result:", (c.until(isres, 40, k) or {}).get("result"))
c.brief(); c.p.stdin.close(); c.p.wait(15)
print("=== HOOKS"); [print(json.dumps(r, ensure_ascii=False)[:900]) for r in log(R)]
print(open(f"{D}/err-{R}.txt").read()[:1500])
