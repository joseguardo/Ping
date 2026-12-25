import re
src = open("t5.py").read().split("try:\n")[0].replace('"--dangerously-bypass-hook-trust", ', ''); exec(src)
def q(t): 
    r = subprocess.run([CX, "queue", "--thread", tid, "--message", t], capture_output=True, text=True, cwd=W, timeout=20); return r.returncode
try:
    call("initialize", {"clientInfo": {"name": "ping_spike", "title": "Ping spike", "version": "0"}, "capabilities": {"experimentalApi": True}}); c.send({"method": "initialized"})
    tid = call("thread/start", {"cwd": W, "approvalPolicy": "never", "sandbox": "read-only"})["thread"]["id"]; print("thread", tid)
    call("turn/start", {"threadId": tid, "input": [{"type": "text", "text": "Reply with only the word ONE"}]})
    for i in range(150):
        if turns(): break
        time.sleep(.1)
    time.sleep(2); t = time.time(); print("idle queue rc", q("Reply with only the word PINGPONG"))
    while time.time() < t + 20 and len(turns()) < 2: time.sleep(.1)
    print("idle session woke:", len(turns()) > 1, round(time.time() - t, 1))
    print("agent said", [m["params"]["item"].get("text") for m in c.msgs if m.get("method") == "item/completed" and m["params"]["item"].get("type") == "agentMessage"])
    print("queue events", [json.dumps(m["params"])[:300] for m in c.msgs if m.get("method") == "thread/queue/changed"][:3])
    print("archived", call("thread/archive", {"threadId": tid}, 5))
finally: c.p.kill()
