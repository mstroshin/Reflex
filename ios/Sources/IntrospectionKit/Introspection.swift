import Foundation

public typealias JSONObject = [String: Any]

@MainActor
public struct IntrospectionAction {
    public let name: String
    fileprivate let description: JSONObject
    fileprivate let invoke: ([String: RequestValue]) throws -> Void

    public init(_ name: String, title: String, perform: @escaping () -> Void) {
        self.name = name
        description = ["name": name, "title": title]
        invoke = { input in
            guard input.isEmpty else { throw RequestError.invalidInput(name) }
            perform()
        }
    }

    public static func text(
        _ name: String, title: String, field: String, perform: @escaping (String) -> Void
    ) -> Self {
        Self(name, title: title, field: field, property: ["type": "string"]) { value in
            guard case .text(let text) = value else { throw RequestError.invalidInput(name) }
            perform(text)
        }
    }

    public static func integer(
        _ name: String, title: String, field: String, perform: @escaping (Int) -> Void
    ) -> Self {
        Self(
            name, title: title, field: field,
            property: ["type": "integer", "minimum": Int32.min, "maximum": Int32.max]
        ) { value in
            guard case .number(let number) = value,
                  number >= Decimal(Int(Int32.min)), number <= Decimal(Int(Int32.max)) else {
                throw RequestError.invalidInput(name)
            }
            let integer = NSDecimalNumber(decimal: number).intValue
            guard number == Decimal(integer) else { throw RequestError.invalidInput(name) }
            perform(integer)
        }
    }

    private init(
        _ name: String, title: String, field: String, property: JSONObject,
        perform: @escaping (RequestValue) throws -> Void
    ) {
        self.name = name
        description = [
            "name": name,
            "title": title,
            "inputSchema": [
                "type": "object",
                "properties": [field: property],
                "required": [field],
                "additionalProperties": false,
            ] as JSONObject,
        ]
        invoke = { input in
            guard input.count == 1, let value = input[field] else {
                throw RequestError.invalidInput(name)
            }
            try perform(value)
        }
    }
}

@MainActor
public struct IntrospectionNode {
    public let name: String
    fileprivate let state: () -> any Encodable
    fileprivate let actions: [IntrospectionAction]
    fileprivate let inheritedActions: [IntrospectionAction]
    fileprivate let child: () -> IntrospectionNode?

    public init(
        name: String,
        state: @escaping () -> any Encodable = { [String: String]() },
        actions: [IntrospectionAction] = [],
        inheritedActions: [IntrospectionAction] = [],
        child: @escaping () -> IntrospectionNode? = { nil }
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

@MainActor
public struct IntrospectionSession {
    private let root: IntrospectionNode

    public init(root: IntrospectionNode) {
        self.root = root
    }

    public func reply(to line: Data) -> Data {
        var response: JSONObject
        do {
            try dispatch(line)
            response = ["ok": true]
        } catch let error as RequestError {
            response = ["ok": false, "error": error.json]
        } catch {
            response = ["ok": false, "error": ["code": "internal_error", "message": "Unexpected error."]]
        }
        do {
            let (node, actions) = root.focus()
            let state = try JSONSerialization.jsonObject(with: JSONEncoder().encode(node.state()))
            response["screen"] = ["name": node.name, "state": state, "actions": actions.map(\.description)]
            return try JSONSerialization.data(withJSONObject: response, options: [.sortedKeys])
        } catch {
            return Data(#"{"ok":false,"error":{"code":"internal_error","message":"Could not encode the screen."}}"#.utf8)
        }
    }

    private func dispatch(_ line: Data) throws {
        guard !hasTrailingComma(line),
              (try? JSONSerialization.jsonObject(with: line)) is JSONObject,
              let request = try? JSONDecoder().decode([String: RequestValue].self, from: line),
              case .text(let command) = request["command"] else {
            throw RequestError.invalidRequest
        }

        switch command {
        case "ls":
            guard request.count == 1 else { throw RequestError.invalidRequest }
        case "run":
            guard Set(request.keys).isSubset(of: ["command", "action", "input"]),
                  case .text(let name) = request["action"], !name.isEmpty else {
                throw RequestError.invalidRequest
            }
            let actions = root.focus().actions
            guard let action = actions.first(where: { $0.name == name }) else {
                throw RequestError.unknownAction(name)
            }
            let input = request["input"] ?? .object([:])
            guard case .object(let object) = input else { throw RequestError.invalidInput(name) }
            try action.invoke(object)
        default:
            throw RequestError.invalidRequest
        }
    }

    private func hasTrailingComma(_ line: Data) -> Bool {
        // JSONDecoder accepts trailing commas. Match quoted strings first to skip their contents.
        let tokens = /"(?:[^"\\]|\\.)*"|,[ \t\r\n]*[}\]]/
        return String(decoding: line, as: UTF8.self).matches(of: tokens).contains { $0.output.first == "," }
    }
}

private enum RequestValue: Decodable {
    case text(String)
    case number(Decimal)
    case object([String: RequestValue])
    case unsupported

    init(from decoder: any Decoder) throws {
        let container = try decoder.singleValueContainer()
        if let text = try? container.decode(String.self) {
            self = .text(text)
        } else if let number = try? container.decode(Decimal.self) {
            self = .number(number)
        } else if let object = try? container.decode([String: Self].self) {
            self = .object(object)
        } else {
            self = .unsupported
        }
    }
}

private enum RequestError: Error {
    case invalidRequest
    case unknownAction(String)
    case invalidInput(String)

    var json: JSONObject {
        switch self {
        case .invalidRequest:
            ["code": "invalid_request", "message": "Expected an ls or run request."]
        case .unknownAction(let name):
            ["code": "unknown_action", "message": "Action \(name) is unavailable on this screen."]
        case .invalidInput(let name):
            ["code": "invalid_input", "message": "Input for \(name) does not match its schema."]
        }
    }
}
