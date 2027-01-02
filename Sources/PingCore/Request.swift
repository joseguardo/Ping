import Foundation

public struct Question {
    public let text: String, options: [String], multi: Bool
}

/// Lo contestado hasta ahora en una tarjeta con varias preguntas, por posición.
public struct Answers {
    public private(set) var at = 0, given: [Int: String] = [:]
    public var picks: [Int: Set<String>] = [:]   // casillas marcadas, enviadas o no
    public init() {}
    /// Guarda la respuesta a la pregunta actual y pasa a la siguiente sin contestar, volviendo a las saltadas. True si ya están todas.
    public mutating func answer(_ a: String, of n: Int) -> Bool {
        given[at] = a
        guard let i = (1...max(n, 1)).lazy.map({ [at] in (at + $0) % max(n, 1) }).first(where: { given[$0] == nil }) else { return true }
        at = i; return false
    }
    /// Cambia una respuesta ya dada sin moverse de pregunta; nil la deja sin contestar.
    public mutating func change(_ a: String?) { if given[at] != nil { given[at] = a } }
    public mutating func move(_ d: Int, of n: Int) { at = min(max(at + d, 0), max(n - 1, 0)) }
}

/// Algo que un agente está pidiendo, y cómo contestarle en su formato.
public struct Request: Identifiable {
    public enum Kind { case permission, question, plan }
    public let id = UUID(), agent: Agent, session: String, tool: String, input: JSON, suggestions: [JSON], sub: Bool, at = Date()

    public init(agent: Agent, session: String, event: JSON) {
        self.agent = agent; self.session = session
        sub = event["agent_id"] != nil   // la pide un subagente
        tool = event["tool_name"] as? String ?? "?"
        input = event["tool_input"] as? JSON ?? [:]
        suggestions = event["permission_suggestions"] as? [JSON] ?? []
    }

    public var questions: [Question] {
        (input["questions"] as? [JSON] ?? []).compactMap { q in
            guard let t = q["question"] as? String else { return nil }
            return Question(text: t, options: (q["options"] as? [JSON] ?? []).compactMap { $0["label"] as? String }, multi: q["multiSelect"] as? Bool ?? false)
        }
    }
    public var kind: Kind {
        guard agent == .claude else { return .permission }
        if tool == "AskUserQuestion", !questions.isEmpty { return .question }
        return tool == "ExitPlanMode" ? .plan : .permission
    }
    /// Lo que «aprobar todo» puede contestar solo: permisos, nunca preguntas ni planes.
    public var automatic: Bool { kind == .permission && !["AskUserQuestion", "ExitPlanMode"].contains(tool) }
    /// Texto íntegro de lo que se va a aprobar: nunca se resume.
    public var body: String {
        func s(_ k: String) -> String? { input[k] as? String }
        if kind == .plan { return s("plan") ?? "" }
        if let c = s("command") { return c }
        if let c = input["command"] as? [String] { return c.joined(separator: " ") }
        if let f = s("file_path") {
            if let n = s("content") { return "\(tool) \(f)\n\n\(n)" }
            if let o = s("old_string"), let n = s("new_string") {
                return "\(tool) \(f)\n\n" + (o.split(separator: "\n", omittingEmptySubsequences: false).map { "- " + $0 } + n.split(separator: "\n", omittingEmptySubsequences: false).map { "+ " + $0 }).joined(separator: "\n")
            }
        }
        return input.isEmpty ? tool : tool + "\n" + Wire.text(input, pretty: true)
    }

    var rules: [JSON] { suggestions.filter { $0["type"] as? String == "addRules" && $0["behavior"] as? String == "allow" } }
    /// Qué se permitiría «siempre», o nil si el agente no lo ofrece.
    public var alwaysRule: String? {
        guard agent == .claude, kind == .permission, !rules.isEmpty else { return nil }
        return rules.flatMap { $0["rules"] as? [JSON] ?? [] }.map { r in
            (r["toolName"] as? String ?? tool) + ((r["ruleContent"] as? String).map { "(\($0))" } ?? "")
        }.joined(separator: ", ")
    }

    /// ¿Este PostToolUse corresponde a esta petición? (El hook no trae identificador.)
    public func matches(_ event: JSON) -> Bool {
        guard event["tool_name"] as? String == tool else { return false }
        return kind != .permission || (event["tool_input"] as? NSDictionary) == (input as NSDictionary)
    }

    func decide(_ d: JSON) -> Reply {
        Reply(stdout: Wire.text(["hookSpecificOutput": ["hookEventName": "PermissionRequest", "decision": d] as JSON]))
    }
    public func allow(always: Bool = false) -> Reply {
        var d: JSON = ["behavior": "allow"]
        if kind == .plan { d["updatedInput"] = input }
        if always, alwaysRule != nil { d["updatedPermissions"] = rules }
        return decide(d)
    }
    public func answer(_ a: [String: String]) -> Reply {
        var i = input; i["answers"] = a
        return decide(["behavior": "allow", "updatedInput": i])
    }
    public func deny() -> Reply { decide(["behavior": "deny", "message": "Denied by the user from Ping."]) }
    /// Aprueba el plan con el texto cambiado por el usuario: Claude recibe «Approved Plan (edited by user)».
    public func approve(plan: String) -> Reply {
        var i = input; i["plan"] = plan
        return decide(["behavior": "allow", "updatedInput": i])
    }
    /// Devuelve el plan con un comentario; la sesión sigue en modo plan y presenta otro.
    public func revise(_ comment: String) -> Reply {
        decide(["behavior": "deny", "message": "The user wants changes to the plan before approving it. Their comment, sent from Ping:\n\n\(comment)\n\nRevise the plan and present it again with ExitPlanMode."])
    }
}

public enum Prompt {
    /// Añade las rutas al final: tanto Claude como Codex saben abrir archivos e imágenes por su ruta.
    public static func attach(_ t: String, _ files: [String]) -> String {
        if files.isEmpty { return t }
        return (t.isEmpty ? "Mira los archivos adjuntos." : t) + "\n\nArchivos adjuntos (ábrelos antes de responder):\n" + files.map { "- " + $0 }.joined(separator: "\n")
    }
    /// Despierta una sesión inactiva de Claude (asyncRewake, código 2).
    public static func wake(_ t: String) -> Reply {
        Reply(stderr: "The user sent this message from Ping, their agent control panel. Treat it as their next prompt:\n\n\(t)", code: 2)
    }
}
