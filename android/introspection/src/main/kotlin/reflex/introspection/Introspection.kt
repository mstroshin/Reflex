package reflex.introspection

import kotlinx.serialization.SerializationException
import kotlinx.serialization.json.*

internal class IntrospectionAction private constructor(
    val name: String,
    title: String,
    schema: JsonObject?,
    val invoke: (JsonObject) -> Unit,
) {
    val description = buildJsonObject {
        put("name", name)
        put("title", title)
        schema?.let { put("inputSchema", it) }
    }

    constructor(name: String, title: String, perform: () -> Unit) : this(name, title, null, { input ->
        if (input.isNotEmpty()) throw RequestError.invalidInput(name)
        perform()
    })

    companion object {
        fun text(name: String, title: String, field: String, perform: (String) -> Unit) =
            withInput(name, title, field, buildJsonObject { put("type", "string") }) { value ->
                val text = value.stringValue() ?: throw RequestError.invalidInput(name)
                perform(text)
            }

        fun integer(name: String, title: String, field: String, perform: (Int) -> Unit) =
            withInput(name, title, field, buildJsonObject {
                put("type", "integer")
                put("minimum", Int.MIN_VALUE)
                put("maximum", Int.MAX_VALUE)
            }) { value ->
                val primitive = value as? JsonPrimitive
                val number = primitive?.takeUnless { it.isString }?.content?.toBigDecimalOrNull()
                val integer = try {
                    number?.intValueExact()
                } catch (_: ArithmeticException) {
                    null
                } ?: throw RequestError.invalidInput(name)
                perform(integer)
            }

        private fun withInput(
            name: String, title: String, field: String, property: JsonObject, perform: (JsonElement) -> Unit,
        ): IntrospectionAction {
            val schema = buildJsonObject {
                put("type", "object")
                putJsonObject("properties") { put(field, property) }
                putJsonArray("required") { add(field) }
                put("additionalProperties", false)
            }
            return IntrospectionAction(name, title, schema) { input ->
                val value = input[field]
                if (input.size != 1 || value == null) throw RequestError.invalidInput(name)
                perform(value)
            }
        }
    }
}

internal class IntrospectionNode(
    val name: String,
    val state: () -> JsonObject = { buildJsonObject {} },
    val actions: List<IntrospectionAction> = emptyList(),
    val inheritedActions: List<IntrospectionAction> = emptyList(),
    val child: () -> IntrospectionNode? = { null },
) {
    fun focus(): Pair<IntrospectionNode, List<IntrospectionAction>> {
        var node = this
        val ancestors = mutableListOf<List<IntrospectionAction>>()
        while (true) {
            val child = node.child() ?: break
            ancestors.add(node.inheritedActions)
            node = child
        }
        return node to (node.actions + ancestors.asReversed().flatten()).distinctBy { it.name }
    }
}

internal class IntrospectionSession(private val root: IntrospectionNode) {
    fun reply(line: String): String {
        val error = try {
            dispatch(line)
            null
        } catch (error: RequestError) {
            error
        }
        val (node, actions) = root.focus()
        return buildJsonObject {
            put("ok", error == null)
            if (error != null) putJsonObject("error") {
                put("code", error.code)
                put("message", error.message)
            }
            putJsonObject("screen") {
                put("name", node.name)
                put("state", node.state())
                put("actions", JsonArray(actions.map { it.description }))
            }
        }.toString()
    }

    private fun dispatch(line: String) {
        val request = try {
            (Json.parseToJsonElement(line) as? JsonObject)?.takeIf { it.hasValidLiterals() }
        } catch (_: SerializationException) {
            null
        } ?: throw RequestError.invalidRequest()

        when (request["command"].stringValue()) {
            "ls" -> if (request.size != 1) throw RequestError.invalidRequest()
            "run" -> {
                val name = request["action"].stringValue()?.takeIf { it.isNotEmpty() }
                if (name == null || !setOf("command", "action", "input").containsAll(request.keys)) {
                    throw RequestError.invalidRequest()
                }
                val action = root.focus().second.firstOrNull { it.name == name }
                    ?: throw RequestError.unknownAction(name)
                val input = request["input"] ?: buildJsonObject {}
                action.invoke(input as? JsonObject ?: throw RequestError.invalidInput(name))
            }
            else -> throw RequestError.invalidRequest()
        }
    }
}

internal fun JsonElement?.stringValue(): String? =
    (this as? JsonPrimitive)?.takeIf { it.isString }?.content

private val jsonNumber = Regex("""-?(0|[1-9][0-9]*)(\.[0-9]+)?([eE][+-]?[0-9]+)?""")

private fun JsonElement.hasValidLiterals(): Boolean = when (this) {
    is JsonObject -> values.all { it.hasValidLiterals() }
    is JsonArray -> all { it.hasValidLiterals() }
    is JsonPrimitive -> isString || content in setOf("true", "false", "null") || jsonNumber.matches(content)
}

private class RequestError(val code: String, override val message: String) : Exception(message) {
    companion object {
        fun invalidRequest() = RequestError("invalid_request", "Expected an ls or run request.")
        fun unknownAction(name: String) =
            RequestError("unknown_action", "Action $name is unavailable on this screen.")
        fun invalidInput(name: String) =
            RequestError("invalid_input", "Input for $name does not match its schema.")
    }
}
