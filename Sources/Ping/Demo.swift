import AppKit
import Foundation
import PingCore

@MainActor enum Demo {
    static let scenes = ["idle", "run", "wait", "ask", "asks", "plan", "long", "done", "panel", "detail", "empty", "md", "mdplan", "files", "md2", "term", "projterm", "new", "planedit", "auto", "settings", "working", "voice", "count", "cloud", "cloudsend", "cloudfail"]
    static func load(_ s: Store, _ n: String) {
        func mk(_ id: String, _ a: Agent, _ name: String, _ repo: String, _ st: St, _ sec: Double, _ last: String) -> Session {
            Session(id: id, agent: a, name: name, cwd: "/x/" + repo, st: st, since: Date(timeIntervalSinceNow: -sec), last: last)
        }
        let x = n == "idle" ? St.idle : .run
        var l = [mk("1", .claude, "Token rotation", "api", x, 252, "Moving the revocation to after the new token is issued."),
                 mk("2", .claude, "User migration", "db", ["wait", "panel", "long", "plan"].contains(n) ? .wait : x, 98, "The migration is ready to test."),
                 mk("3", .codex, "Flaky tests", "web", x, 41, "Found the test that sometimes fails."),
                 mk("4", .claude, "New icons", "web", ["done", "panel", "detail"].contains(n) ? .done : .idle, 360, "Replaced all 14 icons and the build passes. Light mode still needs a check."),
                 mk("5", .codex, "Document the API", "docs", .idle, 2820, "All 9 public endpoints are documented.")]
        if n == "ask" || n == "asks" { l[2] = mk("3", .claude, "Flaky tests", "web", .wait, 41, "") }
        if n == "empty" { l = [] }
        for (i, t, b) in [(0, nil, "main"), (1, "email-signup", "feat/email-signup"), (2, nil, "main"), (3, "new-icons", "new-icons")] as [(Int, String?, String)] where i < l.count { l[i].place = Place(main: l[i].cwd, tree: t, branch: b) }
        s.sessions = Dictionary(uniqueKeysWithValues: l.map { ($0.id, $0) }); s.selected = nil
        func rq(_ id: String, _ t: String, _ i: JSON, _ sug: [JSON] = []) -> Request { Request(agent: .claude, session: id, event: ["tool_name": t, "tool_input": i, "permission_suggestions": sug]) }
        let cmd = "npm run db:migrate -- --env staging"
        let rule: [JSON] = [["type": "addRules", "behavior": "allow", "destination": "localSettings", "rules": [["toolName": "Bash", "ruleContent": cmd]]]]
        let md = """
        ## Done: token rotation
        Changed **`session.ts`** so revocation happens *after* the token is issued. Details in [session.ts](src/auth/session.ts#L42) and the [guide](https://example.com).

        1. Issue the new token
        2. Revoke the old one
           - only if `exp` has passed
           - ~~always~~
        - [x] Tests passing
        - [ ] Test on staging

        ```ts
        const next = await issue(user)
        await db.sessions.revoke(old.id) // after, not before
        ```

        | Case | Before | Now |
        |---|---|---|
        | Active session | was closed | **stays open** |
        | Expired | `401` | `401` |

        > Note: deploy the migration first.

        ---
        Shall I push it?
        """
        s.demoFiles = n == "files" ? ["/System/Library/CoreServices/DefaultDesktop.heic", "/x/web/final sales report.pdf"].map { URL(fileURLWithPath: $0) } : []
        if n == "md" || n == "md2" { s.sessions["4"]?.last = n == "md" ? md : "```ts" + md.components(separatedBy: "```ts")[1]; s.sessions["4"]?.st = .done; s.requests = [] }
        switch n {
        case "planedit": s.requests = [rq("2", "ExitPlanMode", ["plan": md])]; s.drafts[s.requests[0].id] = md
        case "mdplan": s.requests = [rq("2", "ExitPlanMode", ["plan": md])]
        case "wait", "panel": s.requests = [rq("2", "Bash", ["command": cmd], rule)]
        case "ask": s.requests = [rq("3", "AskUserQuestion", ["questions": [["question": "What should I do with the flaky test?", "multiSelect": false, "options": [["label": "Fix the cause"], ["label": "Retry 3 times"], ["label": "Skip it for now"]]] as JSON]])]
        case "asks":
            s.requests = [rq("3", "AskUserQuestion", ["questions": [["question": "What should I do with the flaky test?", "options": [["label": "Fix the cause"], ["label": "Retry 3 times"]]], ["question": "Which browsers should I cover?", "multiSelect": true, "options": [["label": "Safari"], ["label": "Chrome"], ["label": "Firefox"]]], ["question": "Where should it run?", "options": [["label": "On every push"], ["label": "Nightly"]]]] as [JSON]])]
            s.answer(s.requests[0], "Fix the cause", picked: true); s.answers[s.requests[0].id]?.picks[1] = ["Safari"]
        case "plan": s.requests = [rq("2", "ExitPlanMode", ["plan": "1. Add the email_verified column\n2. Backfill it from the signup log\n3. Require it at login\n4. Test on staging"])]
        case "long": s.requests = [rq("2", "Bash", ["command": (1...30).map { "psql -c \"update users set shard = \($0) where id % 30 = \($0 - 1)\"" }.joined(separator: "\n")], rule)]
        default: s.requests = []
        }
        s.mode = ["wait", "ask", "asks", "plan", "long", "mdplan", "planedit"].contains(n) ? .card : ["panel", "detail", "empty", "md", "files", "md2", "term", "projterm", "new", "settings", "working", "voice", "count"].contains(n) ? .panel : .min
        s.away = n == "cloud" ? [Away(id: "session_demo", title: "Dark mode", cwd: "/x/web", tree: "/x/web-cloud", branch: "ping/dark-mode-3f9a1c", repo: "acme/web", date: Date())] : []
        s.sending = nil
        if n.hasPrefix("cloudsend") || n == "cloudfail" {
            let c = Cargo(root: "/x/web", head: "", repo: "acme/web", changed: ["src/icons/index.ts", "src/theme/light.css"], untracked: ["src/icons/new/calendar.svg", "notes.txt"], ahead: 2, open: true)
            s.sending = Sending(id: "4", step: n == "cloudfail" ? .failed(T("Hace falta que «origin» sea un repositorio de GitHub")) : .ready, cargo: c, picked: ["src/icons/new/calendar.svg"])
        }
        if n.hasPrefix("cloud") { s.mode = .panel }
        if n == "auto" { s.sessions["4"]?.auto = true; s.mode = .panel }
        s.settings = n == "settings"
        s.creating = n == "new" ? "/x/web" : nil
        if n == "projterm" { s.project = "/x/web"; s.terms.show("/x/web") } else { s.project = nil }
        if n == "term" { s.terms.show("/x/web") } else if n != "projterm" { s.terms.shown = [] }
        if ["detail", "md", "md2", "files", "term", "auto", "voice", "count"].contains(n) { s.selected = "4" }
        if n == "working" { s.selected = "1" }
        s.voice.cancel(); s.unsent["4"] = nil
        if n == "voice" || n == "count" {
            s.unsent["4"] = ("Check light mode and open a pull request", [])
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) { s.voice.pose(n == "voice" ? .listening : .sending(3)) }
        }
    }
    /// Órdenes para scripts/test.py. Solo existen con PING_TEST=1.
    static func command(_ s: Store, _ t: String, _ m: JSON, _ c: Call) {
        let id = m["session"] as? String ?? "", r = s.requests.first { $0.session == id }
        func reply(_ t: String) { c.reply(Reply(stdout: t)) }
        func far(_ s: Store) -> [JSON] { s.away.map { ["id": $0.id, "branch": $0.branch, "tree": $0.tree, "cwd": $0.cwd, "url": $0.url.absoluteString, "note": $0.note ?? ""] } }
        switch t {
        case "allow": if let r { s.resolve(r, r.allow()) }
        case "always": if let r { s.resolve(r, r.allow(always: true)) }
        case "auto": s.auto(id, m["on"] as? Bool ?? true)
        case "stop": s.stop(id)
        case "cloud":
            switch m["do"] as? String {
            case "check": s.toCloud(id)
            case "tick": s.tick(m["text"] as? String ?? "")
            case "ship": s.unsent["cloud" + id] = (m["text"] as? String ?? "", []); s.ship()
            case "ship2": s.ship(); s.ship()
            case "back": s.bringBack(id)
            case "forget": s.forget(id)
            case "cancel": s.sending = nil
            default: break
            }
            let q = s.sending, c = q?.cargo
            return c.map { c in Wire.text(["step": "\(q!.step)", "changed": c.changed, "untracked": c.untracked, "ahead": c.ahead, "repo": c.repo, "open": c.open.map { $0 ? "si" : "no" } ?? "?", "notice": s.sessions[id]?.notice ?? "", "away": far(s), "project": s.project ?? ""] as JSON) }.map { reply($0) }
                ?? reply(Wire.text(["step": "", "notice": s.sessions[id]?.notice ?? "", "away": far(s), "project": s.project ?? "", "groups": s.projects.map { ["id": $0.id, "away": $0.away.count] as JSON }] as JSON))
        case "quit": s.terms.quit(); return
        case "deny": if let r { s.resolve(r, r.deny()) }
        case "editplan": if let r { s.resolve(r, r.approve(plan: m["text"] as? String ?? "")) }
        case "revise": if let r { s.resolve(r, r.revise(m["text"] as? String ?? "")) }
        case "start":
            s.note = nil; s.start(m["text"] as? String ?? "", in: m["cwd"] as? String ?? "", plan: m["plan"] as? Bool ?? false, free: m["free"] as? Bool ?? false, files: (m["files"] as? [String] ?? []).map { URL(fileURLWithPath: $0) })
            return c.reply(Reply(stdout: Wire.text(["error": s.note ?? "", "project": s.project ?? ""])))
        case "plus": s.new(m["cwd"] as? String ?? "", form: m["form"] as? Bool ?? false)
        case "fits": return c.reply(Reply(stdout: Wire.text(["mode": s.editors.mode ?? "", "plan": s.fits(plan: true, free: false), "free": s.fits(plan: false, free: true), "normal": s.fits(plan: false, free: false)] as JSON)))
        case "jumps":
            defer { Jump.log = [] }
            return c.reply(Reply(stdout: Wire.text(["log": Jump.log, "opening": s.opening ?? "", "note": s.note ?? "", "creating": s.creating ?? ""] as JSON)))
        case "startterm":
            let t = s.terms.active(m["cwd"] as? String ?? "")
            if m["close"] as? Bool == true { if let t { s.terms.remove(t) }; s.project = nil }
            else if let k = m["text"] as? String { t?.view.send(txt: k) }
            return c.reply(Reply(stdout: Wire.text(["text": t.map { String(decoding: $0.view.getTerminal().getBufferAsData(), as: UTF8.self) } ?? "", "busy": t?.busy ?? false] as JSON)))
        case "open": s.project = nil; if let p = s.sessions[id]?.pid, s.terms.owner(p) != nil { s.open(id) }; return c.reply(Reply(stdout: Wire.text(["project": s.project ?? ""])))
        case "answer": if let r { s.resolve(r, r.answer(m["answers"] as? [String: String] ?? [:])) }
        case "pick": if let r { s.answer(r, m["text"] as? String ?? "", picked: true) }
        case "tick": if let r { s.tick(r, m["text"] as? String ?? "") }
        case "move": if let r { s.move(r, m["by"] as? Int ?? 1) }
        case "send": s.send(m["text"] as? String ?? "", to: id, files: (m["files"] as? [String] ?? []).map { URL(fileURLWithPath: $0) })
        case "keys":   // teclas de verdad en el campo del prompt: «\n» es Intro y «⇧» es Mayús+Intro
            func field(_ v: NSView?) -> NSTextField? { guard let v else { return nil }; if let f = v as? NSTextField, f.isEditable { return f }; return v.subviews.lazy.compactMap(field).first }
            guard let w = s.panel, let f = field(w.contentView) else { return c.reply(Reply(stdout: Wire.text(["text": "sin campo"]))) }
            if f.currentEditor() == nil { w.makeFirstResponder(f) }
            for k in m["text"] as? String ?? "" {
                let shift = k == "⇧", enter = shift || k == "\n", t: String = enter ? "\r" : String(k), mods: NSEvent.ModifierFlags = shift ? [.shift] : []
                if let e = NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: mods, timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: w.windowNumber, context: nil, characters: t, charactersIgnoringModifiers: t, isARepeat: false, keyCode: enter ? 36 : 0) { w.sendEvent(e) }
            }
            return c.reply(Reply(stdout: Wire.text(["text": f.currentEditor()?.string ?? f.stringValue])))
        case "drag":   // ratón de verdad sobre la ventana: desde un punto (negativo: desde el lado contrario) y cuánto se mueve
            guard let w = s.panel as? PingPanel else { break }
            if let v = m["vertical"] as? Bool { s.vertical = v }
            if m["reset"] as? Bool == true { s.creating = nil; s.settings = false; s.unsize() }
            if let p = m["from"] as? [Double], let d = m["by"] as? [Double] {
                let a = NSPoint(x: p[0] < 0 ? w.frame.width + p[0] : p[0], y: p[1] < 0 ? w.frame.height + p[1] : p[1]), o = w.convertPoint(toScreen: a)
                func send(_ t: NSEvent.EventType, _ k: Double) {
                    w.pointer = { .init(x: o.x + d[0] * k, y: o.y + d[1] * k) }
                    if let e = NSEvent.mouseEvent(with: t, location: a, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: w.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: 1) { w.sendEvent(e) }
                }
                send(.leftMouseDown, 0)
                if d != [0, 0] { send(.leftMouseDragged, 0.5); send(.leftMouseDragged, 1) }
                // Suelta cuando ya se ha dibujado, como al arrastrar a mano.
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) { send(.leftMouseUp, 1) }
            }
            let f = w.frame, v = w.screen?.visibleFrame ?? .zero
            return c.reply(Reply(stdout: Wire.text(["l": f.minX, "r": f.maxX, "b": f.minY, "t": f.maxY, "w": f.width, "h": f.height, "size": [s.size.width, s.size.height], "pill": s.pill, "screen": [v.width, v.height], "mode": "\(s.mode)"] as JSON)))
        case "sync": s.sync()
        case "config":
            var good = true
            if let l = (m["lang"] as? String).flatMap(Lang.init) { s.lang = l }
            if let t = m["tone"] as? String { s.choose(t.isEmpty ? nil : t) }
            if let f = m["file"] as? String { good = s.load(URL(fileURLWithPath: f)) }
            if m["play"] as? Bool == true { s.chime() }
            if let l = m["light"] as? Bool { s.light = l }
            if let p = m["pair"] as? String { if p.isEmpty { s.pair = .original(light: s.light) } else if let p = Pair(p) { s.pair = p } else { good = false } }
            let tones = { (l: Bool) in Dictionary(uniqueKeysWithValues: zip(Tone.allCases.map { "\($0)" }, Theme.shades(l ? Theme.light : Theme.dark, light: l).map(Int.init))) }
            return c.reply(Reply(stdout: Wire.text(["ok": good, "lang": s.lang.rawValue, "sound": s.sound, "tone": s.tone, "file": s.file?.lastPathComponent ?? "", "playing": s.playing?.isPlaying ?? false, "seconds": s.playing?.duration ?? 0, "dark": tones(false), "light": tones(true), "ansi": Theme.ansi(light: s.light).map(Int.init), "presets": Pair.presets(light: s.light).map(\.pair.text)] as JSON)))
        case "back": s.back()
        case "toggle": s.toggle()
        case "show": s.show()
        case "shortcut":
            if let t = m["set"] as? String { s.shortcut = t.isEmpty ? nil : Shortcut(t) }
            if let t = m["dictate"] as? String { HotKey.shared.set(.speak, t.isEmpty ? nil : Shortcut(t), s) }
            return c.reply(Reply(stdout: Wire.text(["name": s.shortcut?.name ?? "", "text": s.shortcut?.text ?? "", "dictate": s.dictate?.name ?? "", "note": HotKey.shared.notes[.speak] ?? ""])))
        case "voice":   // un dictado sin micrófono
            let ear = s.voice.ear as? FakeEar ?? FakeEar(); s.voice.ear = ear
            if let a = m["auto"] as? Bool { s.autosend = a }
            if let l = (m["tongue"] as? String).flatMap(Tongue.init) { s.tongue = l }
            if let e = m["end"] as? String { ear.final = (e, (m["lang"] as? String).flatMap(Tongue.init) ?? .es) }
            ear.slow = m["slow"] as? Bool ?? false
            switch m["do"] as? String {
            case "press": s.voice.press()
            case "release": s.voice.release()
            case "tap": s.voice.tap()
            case "click": s.voice.click()
            case "esc": if let w = s.panel, let e = NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [], timestamp: 0, windowNumber: w.windowNumber, context: nil, characters: "\u{1b}", charactersIgnoringModifiers: "\u{1b}", isARepeat: false, keyCode: 53) { w.sendEvent(e) }
            case "say": ear.heard?(m["text"] as? String ?? "")
            case "deny": ear.failed?(.microphone)
            case "finish": ear.finish()
            default: break
            }
            return c.reply(Reply(stdout: Wire.text(["state": "\(s.voice.state)", "note": s.voice.note ?? "", "first": ear.first.map { "\($0)" } ?? "", "both": ear.both, "on": ear.on, "unsent": s.unsent[id]?.text ?? "", "mode": "\(s.mode)", "selected": s.selected ?? "", "requests": s.requests.count] as JSON)))
        case "ui": s.popped = nil; if let v = m["vertical"] as? Bool { s.vertical = v }; s.mode = m["mode"] as? String == "panel" ? .panel : .min; s.selected = m["select"] as? String; s.project = m["project"] as? String
        case "termin": s.terms.show(m["cwd"] as? String ?? ""); if m["add"] as? Bool == true { s.terms.add(m["cwd"] as? String ?? "") }; s.terms.active(m["cwd"] as? String ?? "")?.view.send(txt: m["text"] as? String ?? "")
        case "claude": s.terms.add(m["cwd"] as? String ?? "", claude: m["args"] as? [String] ?? [])
        case "screens": return c.reply(Reply(stdout: Wire.text(["t": (s.terms.all[m["cwd"] as? String ?? ""] ?? []).map { ["text": String(decoding: $0.view.getTerminal().getBufferAsData(), as: UTF8.self)] }] as JSON)))
        case "dump": return c.reply(Reply(stdout: Wire.text(["s": s.sessions.mapValues { ["st": "\($0.st)", "queued": $0.queued.count, "tree": $0.tree ?? "", "project": $0.project, "cwd": $0.cwd, "notice": $0.notice ?? "", "last": $0.last ?? ""] as JSON }, "requests": s.requests.count, "terms": s.terms.all.mapValues { $0.map { Int($0.view.process.shellPid) } }] as JSON)))
        case "term": if let x = s.sessions[id] { s.terms.show(x.cwd); s.terms.active(x.cwd)?.view.send(txt: m["text"] as? String ?? "") }
        case "termtext":
            let t = s.sessions[id].flatMap { s.terms.active($0.cwd) }
            return c.reply(Reply(stdout: Wire.text(["text": t.map { String(decoding: $0.view.getTerminal().getBufferAsData(), as: UTF8.self) } ?? "", "busy": t?.busy ?? false, "count": s.terms.all.values.joined().count, "pid": Int(t?.view.process.shellPid ?? 0)] as JSON)))
        case "projterm":
            if let p = s.projects.first(where: { $0.sessions.contains { $0.id == id } }) { s.terminal(p) }
            let c0 = s.project ?? ""; s.project = nil; return c.reply(Reply(stdout: Wire.text(["cwd": c0])))
        case "projects": return c.reply(Reply(stdout: Wire.text(["p": s.projects.map { ["name": $0.name, "ids": $0.sessions.map(\.id)] as JSON }])))
        case "md": return c.reply(Reply(stdout: Wire.text(["blocks": Markdown.parse(m["text"] as? String ?? "").map { "\($0)" }])))
        default: break
        }
        let x = s.sessions[id]
        c.reply(Reply(stdout: Wire.text(["st": x.map { "\($0.st)" } ?? "none", "last": x?.last ?? "", "name": x?.title ?? "", "notice": x?.notice ?? "", "tree": x?.tree ?? "", "branch": x?.branch ?? "", "project": x?.project ?? "", "free": x?.free ?? false, "requests": s.requests.filter { $0.session == id }.count, "all": s.requests.count, "mode": "\(s.mode)", "selected": s.selected ?? "", "popped": s.popped ?? "", "body": r?.body ?? "", "at": r.flatMap { s.answers[$0.id]?.at } ?? 0] as JSON)))
    }
}
/// Oído de las pruebas: dice lo que se le manda y no toca el micrófono.
@MainActor final class FakeEar: Listener {
    var heard: (@MainActor (String) -> Void)?, failed: (@MainActor (EarError) -> Void)?, final = ("", Tongue.es), first: Tongue?, both = false, on = false, slow = false
    private var done: (@MainActor (String, Tongue) -> Void)?
    func start(_ first: Tongue, both: Bool, hints: [String], heard: @escaping @MainActor (String) -> Void, failed: @escaping @MainActor (EarError) -> Void) {
        self.first = first; self.both = both; self.heard = heard; self.failed = failed; final = ("", first); on = true
    }
    func stop(_ done: @escaping @MainActor (String, Tongue) -> Void) { on = false; self.done = done; if !slow { finish() } }
    func finish() { let d = done; done = nil; d?(final.0, final.1) }
    func cancel() { on = false; heard = nil; done = nil }
}
