import Foundation
import PingCore

@MainActor enum Demo {
    static let scenes = ["idle", "run", "wait", "ask", "plan", "long", "done", "panel", "detail", "empty", "md", "mdplan", "files", "md2", "term", "projterm", "new", "planedit", "auto", "settings"]
    static func load(_ s: Store, _ n: String) {
        func mk(_ id: String, _ a: Agent, _ name: String, _ repo: String, _ st: St, _ sec: Double, _ last: String) -> Session {
            Session(id: id, agent: a, name: name, cwd: "/x/" + repo, st: st, since: Date(timeIntervalSinceNow: -sec), last: last)
        }
        let x = n == "idle" ? St.idle : .run
        var l = [mk("1", .claude, "Rotación de tokens", "api", x, 252, "Estoy moviendo la revocación después de emitir el token nuevo."),
                 mk("2", .claude, "Migración de usuarios", "db", ["wait", "panel", "long", "plan"].contains(n) ? .wait : x, 98, "La migración está lista para probarse."),
                 mk("3", .codex, "Tests inestables", "web", x, 41, "He encontrado el test que falla a veces."),
                 mk("4", .claude, "Iconos nuevos", "web", ["done", "panel", "detail"].contains(n) ? .done : .idle, 360, "He cambiado los 14 iconos y el build pasa. Falta revisar el modo claro."),
                 mk("5", .codex, "Documentar la API", "docs", .idle, 2820, "Documentados los 9 endpoints públicos.")]
        if n == "ask" { l[2] = mk("3", .claude, "Tests inestables", "web", .wait, 41, "") }
        if n == "empty" { l = [] }
        for (i, t, b) in [(0, nil, "main"), (1, "alta-email", "feat/alta-email"), (2, nil, "main"), (3, "iconos-nuevos", "iconos-nuevos")] as [(Int, String?, String)] where i < l.count { l[i].place = Place(main: l[i].cwd, tree: t, branch: b) }
        s.sessions = Dictionary(uniqueKeysWithValues: l.map { ($0.id, $0) }); s.selected = nil
        func rq(_ id: String, _ t: String, _ i: JSON, _ sug: [JSON] = []) -> Request { Request(agent: .claude, session: id, event: ["tool_name": t, "tool_input": i, "permission_suggestions": sug]) }
        let cmd = "npm run db:migrate -- --env staging"
        let rule: [JSON] = [["type": "addRules", "behavior": "allow", "destination": "localSettings", "rules": [["toolName": "Bash", "ruleContent": cmd]]]]
        let md = """
        ## Hecho: rotación de tokens
        He cambiado **`session.ts`** para que la revocación vaya *después* de emitir el token. Detalles en [session.ts](src/auth/session.ts#L42) y en la [guía](https://example.com).

        1. Emitir el token nuevo
        2. Revocar el anterior
           - solo si `exp` ya pasó
           - ~~siempre~~
        - [x] Tests en verde
        - [ ] Probar en staging

        ```ts
        const next = await issue(user)
        await db.sessions.revoke(old.id) // después, no antes
        ```

        | Caso | Antes | Ahora |
        |---|---|---|
        | Sesión activa | se cerraba | **sigue** |
        | Caducada | `401` | `401` |

        > Ojo: hay que desplegar primero la migración.

        ---
        ¿Lo subo?
        """
        s.demoFiles = n == "files" ? ["/System/Library/CoreServices/DefaultDesktop.heic", "/x/web/informe final de ventas.pdf"].map { URL(fileURLWithPath: $0) } : []
        if n == "md" || n == "md2" { s.sessions["4"]?.last = n == "md" ? md : "```ts" + md.components(separatedBy: "```ts")[1]; s.sessions["4"]?.st = .done; s.requests = [] }
        switch n {
        case "planedit": s.requests = [rq("2", "ExitPlanMode", ["plan": md])]; s.drafts[s.requests[0].id] = md
        case "mdplan": s.requests = [rq("2", "ExitPlanMode", ["plan": md])]
        case "wait", "panel": s.requests = [rq("2", "Bash", ["command": cmd], rule)]
        case "ask": s.requests = [rq("3", "AskUserQuestion", ["questions": [["question": "¿Qué hago con el test que falla a veces?", "multiSelect": false, "options": [["label": "Arreglar la causa"], ["label": "Reintentar 3 veces"], ["label": "Omitirlo por ahora"]]] as JSON]])]
        case "plan": s.requests = [rq("2", "ExitPlanMode", ["plan": "1. Añadir la columna email_verified\n2. Rellenarla desde el registro de altas\n3. Cambiar el login para exigirla\n4. Probar en staging"])]
        case "long": s.requests = [rq("2", "Bash", ["command": (1...30).map { "psql -c \"update users set shard = \($0) where id % 30 = \($0 - 1)\"" }.joined(separator: "\n")], rule)]
        default: s.requests = []
        }
        s.mode = ["wait", "ask", "plan", "long", "mdplan", "planedit"].contains(n) ? .card : ["panel", "detail", "empty", "md", "files", "md2", "term", "projterm", "new", "settings"].contains(n) ? .panel : .min
        if n == "auto" { s.sessions["4"]?.auto = true; s.mode = .panel }
        s.settings = n == "settings"
        s.creating = n == "new" ? "/x/web" : nil
        if n == "projterm" { s.project = "/x/web"; s.terms.show("/x/web") } else { s.project = nil }
        if n == "term" { s.terms.show("/x/web") } else if n != "projterm" { s.terms.shown = [] }
        if ["detail", "md", "md2", "files", "term", "auto"].contains(n) { s.selected = "4" }
    }
    /// Órdenes para scripts/test.py. Solo existen con PING_TEST=1.
    static func command(_ s: Store, _ t: String, _ m: JSON, _ c: Call) {
        let id = m["session"] as? String ?? "", r = s.requests.first { $0.session == id }
        switch t {
        case "allow": if let r { s.resolve(r, r.allow()) }
        case "always": if let r { s.resolve(r, r.allow(always: true)) }
        case "auto": s.auto(id, m["on"] as? Bool ?? true)
        case "stop": s.stop(id)
        case "quit": s.terms.quit(); return
        case "deny": if let r { s.resolve(r, r.deny()) }
        case "editplan": if let r { s.resolve(r, r.approve(plan: m["text"] as? String ?? "")) }
        case "revise": if let r { s.resolve(r, r.revise(m["text"] as? String ?? "")) }
        case "start":
            s.note = nil; s.start(m["text"] as? String ?? "", in: m["cwd"] as? String ?? "", plan: m["plan"] as? Bool ?? false, free: m["free"] as? Bool ?? false, files: (m["files"] as? [String] ?? []).map { URL(fileURLWithPath: $0) })
            return c.reply(Reply(stdout: Wire.text(["error": s.note ?? "", "project": s.project ?? ""])))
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
        case "send": s.send(m["text"] as? String ?? "", to: id, files: (m["files"] as? [String] ?? []).map { URL(fileURLWithPath: $0) })
        case "sync": s.sync()
        case "config":
            var good = true
            if let l = (m["lang"] as? String).flatMap(Lang.init) { s.lang = l }
            if let t = m["tone"] as? String { s.choose(t.isEmpty ? nil : t) }
            if let f = m["file"] as? String { good = s.load(URL(fileURLWithPath: f)) }
            if m["play"] as? Bool == true { s.chime() }
            return c.reply(Reply(stdout: Wire.text(["ok": good, "lang": s.lang.rawValue, "sound": s.sound, "tone": s.tone, "file": s.file?.lastPathComponent ?? "", "playing": s.playing?.isPlaying ?? false, "seconds": s.playing?.duration ?? 0] as JSON)))
        case "ui": if let v = m["vertical"] as? Bool { s.vertical = v }; s.mode = m["mode"] as? String == "panel" ? .panel : .min; s.selected = m["select"] as? String; s.project = m["project"] as? String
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
        c.reply(Reply(stdout: Wire.text(["st": x.map { "\($0.st)" } ?? "none", "last": x?.last ?? "", "name": x?.title ?? "", "notice": x?.notice ?? "", "tree": x?.tree ?? "", "branch": x?.branch ?? "", "project": x?.project ?? "", "free": x?.free ?? false, "requests": s.requests.filter { $0.session == id }.count, "all": s.requests.count, "mode": "\(s.mode)", "body": r?.body ?? ""] as JSON)))
    }
}
