import ReflexJSON

@MainActor
public struct IntrospectionAction {
    public let name: String
    fileprivate let description: JSONValue
    fileprivate let invoke: @MainActor ([String: JSONValue]) throws(RequestError) -> Void

    public init(_ name: String, title: String, perform: @escaping @MainActor () -> Void) {
        self.name = name
        description = .object(["name": .string(name), "title": .string(title)])
        invoke = { input throws(RequestError) in
            guard input.isEmpty else { throw .invalidInput(name) }
            perform()
        }
    }

    public static func text(
        _ name: String, title: String, field: String, perform: @escaping @MainActor (String) -> Void
    ) -> Self {
        Self(name, title: title, field: field, property: .object(["type": .string("string")])) {
            value throws(RequestError) in
            guard case .string(let text) = value else { throw .invalidInput(name) }
            perform(text)
        }
    }

    public static func integer(
        _ name: String, title: String, field: String, perform: @escaping @MainActor (Int) -> Void
    ) -> Self {
        let property = JSONValue.object([
            "type": .string("integer"),
            "minimum": .integer(Int(Int32.min)),
            "maximum": .integer(Int(Int32.max)),
        ])
        return Self(name, title: title, field: field, property: property) { value throws(RequestError) in
            guard case .number(let number) = value, let integer = number.exactInt32 else {
                throw .invalidInput(name)
            }
            perform(integer)
        }
    }

    private init(
        _ name: String, title: String, field: String, property: JSONValue,
        perform: @escaping @MainActor (JSONValue) throws(RequestError) -> Void
    ) {
        self.name = name
        description = .object([
            "name": .string(name),
            "title": .string(title),
            "inputSchema": .object([
                "type": .string("object"),
                "properties": .object([field: property]),
                "required": .array([.string(field)]),
                "additionalProperties": .bool(false),
            ]),
        ])
        invoke = { input throws(RequestError) in
            guard input.count == 1, let value = input[field] else { throw .invalidInput(name) }
            try perform(value)
        }
    }
}

@MainActor
public struct IntrospectionNode {
    public let name: String
    fileprivate let state: @MainActor () -> JSONValue
    fileprivate let actions: [IntrospectionAction]
    fileprivate let inheritedActions: [IntrospectionAction]
    fileprivate let child: @MainActor () -> IntrospectionNode?

    public init(
        name: String,
        state: @escaping @MainActor () -> JSONValue = { .object([:]) },
        actions: [IntrospectionAction] = [],
        inheritedActions: [IntrospectionAction] = [],
        child: @escaping @MainActor () -> IntrospectionNode? = { nil }
    ) {
        self.name = name
        self.state = state
        self.actions = actions
        self.inheritedActions = inheritedActions
        self.child = child
    }

    fileprivate func focus() -> (node: IntrospectionNode, actions: [IntrospectionAction]) {
        var node = self
        var ancestors: [[IntrospectionAction]] = []
        while let child = node.child() {
            ancestors.append(node.inheritedActions)
            node = child
        }
        var names = Set<String>()
        let actions = (node.actions + ancestors.reversed().flatMap { $0 })
            .filter { names.insert($0.name).inserted }
        return (node, actions)
    }
}

/// Answers one NDJSON request line with the focused screen, its state and its actions.
@MainActor
public struct IntrospectionSession {
    private let root: IntrospectionNode

    public init(root: IntrospectionNode) {
        self.root = root
    }

    public func reply(to line: String) -> String {
        var response: [String: JSONValue]
        do throws(RequestError) {
            try dispatch(line)
            response = ["ok": .bool(true)]
        } catch {
            response = ["ok": .bool(false), "error": error.json]
        }
        let (node, actions) = root.focus()
        response["screen"] = .object([
            "name": .string(node.name),
            "state": node.state(),
            "actions": .array(actions.map { $0.description }),
        ])
        return JSONValue.object(response).serialized
    }

    private func dispatch(_ line: String) throws(RequestError) {
        guard let parsed = try? JSONValue(parsing: line),
              case .object(let request) = parsed,
              case .string(let command) = request["command"] else {
            throw .invalidRequest
        }

        switch command {
        case "ls":
            guard request.count == 1 else { throw .invalidRequest }
        case "run":
            guard request.keys.allSatisfy({ ["command", "action", "input"].contains($0) }),
                  case .string(let name) = request["action"], !name.isEmpty else {
                throw .invalidRequest
            }
            guard let action = root.focus().actions.first(where: { $0.name == name }) else {
                throw .unknownAction(name)
            }
            guard case .object(let input) = request["input"] ?? .object([:]) else {
                throw .invalidInput(name)
            }
            try action.invoke(input)
        default:
            throw .invalidRequest
        }
    }
}

enum RequestError: Error {
    case invalidRequest
    case unknownAction(String)
    case invalidInput(String)

    var json: JSONValue {
        let (code, message) = switch self {
        case .invalidRequest:
            ("invalid_request", "Expected an ls or run request.")
        case .unknownAction(let name):
            ("unknown_action", "Action \(name) is unavailable on this screen.")
        case .invalidInput(let name):
            ("invalid_input", "Input for \(name) does not match its schema.")
        }
        return .object(["code": .string(code), "message": .string(message)])
    }
}
