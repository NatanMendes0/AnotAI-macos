import Foundation

struct AssistantMessage: Identifiable, Equatable, Codable {
    var id: UUID = UUID()
    let role: String // "user" | "assistant"
    let text: String
    var toolsUsed: [String] = []
    var date: Date = Date()
}

struct ParsedToolCall: Equatable {
    let id: String?
    let name: String
    let arguments: [String: Any]

    static func == (lhs: ParsedToolCall, rhs: ParsedToolCall) -> Bool {
        lhs.id == rhs.id && lhs.name == rhs.name
            && NSDictionary(dictionary: lhs.arguments).isEqual(to: rhs.arguments)
    }
}

enum AssistantTurnOutput: Equatable {
    case finalAnswer(String)
    case toolCalls(rawMessage: [String: Any], calls: [ParsedToolCall])

    static func == (lhs: AssistantTurnOutput, rhs: AssistantTurnOutput) -> Bool {
        switch (lhs, rhs) {
        case (.finalAnswer(let a), .finalAnswer(let b)):
            return a == b
        case (.toolCalls(_, let c1), .toolCalls(_, let c2)):
            return c1 == c2
        default:
            return false
        }
    }
}

/// Conversational AI assistant with direct read/write access to all AnotAI MCP tools.
@MainActor
final class MCPAssistant {
    private let settings: AppSettings
    private let mcpService: MCPService
    nonisolated static let maxSteps = 8
    nonisolated static let maxToolOutputChars = 18_000

    init(store: MeetingStore, settings: AppSettings, recorder: RecordingController? = nil) {
        self.settings = settings
        self.mcpService = MCPService(store: store, settings: settings, recorder: recorder)
    }

    init(settings: AppSettings, mcpService: MCPService) {
        self.settings = settings
        self.mcpService = mcpService
    }

    func ask(
        history: [AssistantMessage],
        question: String,
        onToolActivity: (@MainActor (String) -> Void)? = nil
    ) async throws -> (answer: String, toolsUsed: [String]) {
        guard settings.hasAIConfigured else { throw EnhanceError.notConfigured }

        let enhancer = Enhancer(settings: settings)
        let candidates = enhancer.activeCandidateProviders
        guard !candidates.isEmpty else { throw EnhanceError.notConfigured }

        let tools = mcpService.allTools()
        var lastError: Error = EnhanceError.notConfigured

        for provider in candidates {
            try Task.checkCancellation()
            do {
                return try await runAgent(
                    provider: provider,
                    enhancer: enhancer,
                    tools: tools,
                    history: history,
                    question: question,
                    onToolActivity: onToolActivity
                )
            } catch {
                try Task.checkCancellation()
                lastError = error
            }
        }
        throw lastError
    }

    // MARK: - Agent Loop

    private func runAgent(
        provider: AIProvider,
        enhancer: Enhancer,
        tools: [MCPTool],
        history: [AssistantMessage],
        question: String,
        onToolActivity: (@MainActor (String) -> Void)?
    ) async throws -> (answer: String, toolsUsed: [String]) {
        let nowText = Self.formattedNow()
        let baseSystemPrompt = Self.systemPrompt(currentDateText: nowText)
        let recentHistory = Array(history.suffix(10))

        switch provider {
        case .groq:
            let cfg = enhancer.providerConfig(for: .groq)
            return try await enhancer.executeWithRotation(pool: "llm_groq", keys: cfg.keys) { key in
                try await self.runOpenAIStyleLoop(
                    endpoint: "https://api.groq.com/openai/v1/chat/completions",
                    key: key,
                    model: cfg.model,
                    system: baseSystemPrompt,
                    tools: tools,
                    history: recentHistory,
                    question: question,
                    onToolActivity: onToolActivity
                )
            }

        case .openai:
            let cfg = enhancer.providerConfig(for: .openai)
            let endpoint = cfg.baseURL.hasSuffix("/chat/completions")
                ? cfg.baseURL
                : "\(cfg.baseURL)/chat/completions"
            return try await enhancer.executeWithRotation(pool: "llm_openai", keys: cfg.keys) { key in
                try await self.runOpenAIStyleLoop(
                    endpoint: endpoint,
                    key: key,
                    model: cfg.model,
                    system: baseSystemPrompt,
                    tools: tools,
                    history: recentHistory,
                    question: question,
                    onToolActivity: onToolActivity
                )
            }

        case .gemini:
            let cfg = enhancer.providerConfig(for: .gemini)
            return try await enhancer.executeWithRotation(pool: "llm_gemini", keys: cfg.keys) { key in
                try await self.runGeminiLoop(
                    key: key,
                    model: cfg.model,
                    system: baseSystemPrompt,
                    tools: tools,
                    history: recentHistory,
                    question: question,
                    onToolActivity: onToolActivity
                )
            }

        case .anthropic:
            let cfg = enhancer.providerConfig(for: .anthropic)
            return try await enhancer.executeWithRotation(pool: "llm_anthropic", keys: cfg.keys) { key in
                try await self.runAnthropicLoop(
                    key: key,
                    model: cfg.model,
                    system: baseSystemPrompt,
                    tools: tools,
                    history: recentHistory,
                    question: question,
                    onToolActivity: onToolActivity
                )
            }

        case .ollama:
            let cfg = enhancer.providerConfig(for: .ollama)
            return try await runOllamaLoop(
                baseURL: cfg.baseURL,
                model: cfg.model,
                system: baseSystemPrompt,
                tools: tools,
                history: recentHistory,
                question: question,
                onToolActivity: onToolActivity
            )

        case .auto:
            throw EnhanceError.notConfigured
        }
    }

    // MARK: - OpenAI / Groq Native Loop + JSON Fallback

    private func runOpenAIStyleLoop(
        endpoint: String,
        key: String,
        model: String,
        system: String,
        tools: [MCPTool],
        history: [AssistantMessage],
        question: String,
        onToolActivity: (@MainActor (String) -> Void)?
    ) async throws -> (answer: String, toolsUsed: [String]) {
        guard let url = URL(string: endpoint) else {
            throw EnhanceError.httpError(0, "URL inválida: \(endpoint)")
        }
        var useNativeTools = true
        var messages: [[String: Any]] = [["role": "system", "content": system]]
        for item in history {
            messages.append(["role": item.role == "assistant" ? "assistant" : "user", "content": item.text])
        }
        messages.append(["role": "user", "content": question])

        let openAITools = Self.openAIToolSchemas(from: tools)
        var toolsUsed: [String] = []

        for step in 0..<Self.maxSteps {
            try Task.checkCancellation()
            var body: [String: Any] = [
                "model": model,
                "stream": false,
                "temperature": 0.2,
                "max_tokens": 2048,
                "messages": messages,
            ]
            if useNativeTools {
                body["tools"] = openAITools
                body["tool_choice"] = "auto"
            }

            var req = URLRequest(url: url)
            req.httpMethod = "POST"
            req.timeoutInterval = 180
            req.setValue("Bearer \(key)", forHTTPHeaderField: "Authorization")
            req.setValue("application/json", forHTTPHeaderField: "Content-Type")
            req.httpBody = try JSONSerialization.data(withJSONObject: body)

            let (data, resp) = try await URLSession.shared.data(for: req)
            let code = (resp as? HTTPURLResponse)?.statusCode ?? 0

            if !(200..<300).contains(code) {
                if useNativeTools && (code == 400 || code == 422) && step == 0 {
                    useNativeTools = false
                    messages[0] = ["role": "system", "content": system + "\n\n" + Self.reactToolInstructions(from: tools)]
                    continue
                }
                throw EnhanceError.httpError(code, Enhancer.errorMessage(from: data))
            }

            let parsed = try Self.parseOpenAIStyleTurn(from: data)
            switch parsed {
            case .toolCalls(let rawMsg, let calls):
                messages.append(rawMsg)
                for call in calls {
                    recordTool(call.name, into: &toolsUsed, notify: onToolActivity)
                    let result = await executeMCPTool(name: call.name, arguments: call.arguments)
                    messages.append([
                        "role": "tool",
                        "tool_call_id": call.id ?? call.name,
                        "content": result,
                    ])
                }

            case .finalAnswer(let text):
                if let fallbackCall = Self.parseFallbackToolCall(from: text) {
                    recordTool(fallbackCall.name, into: &toolsUsed, notify: onToolActivity)
                    let result = await executeMCPTool(name: fallbackCall.name, arguments: fallbackCall.arguments)
                    messages.append(["role": "assistant", "content": text])
                    messages.append(["role": "user", "content": Self.toolObservationPrompt(name: fallbackCall.name, result: result)])
                    continue
                }
                return (text, toolsUsed)
            }
        }

        throw EnhanceError.httpError(0, "Limite de consultas às ferramentas atingido antes da resposta final.")
    }

    // MARK: - Gemini Native Loop + JSON Fallback

    private func runGeminiLoop(
        key: String,
        model: String,
        system: String,
        tools: [MCPTool],
        history: [AssistantMessage],
        question: String,
        onToolActivity: (@MainActor (String) -> Void)?
    ) async throws -> (answer: String, toolsUsed: [String]) {
        let cleanModel = model.hasPrefix("models/") ? String(model.dropFirst(7)) : model
        let encoded = cleanModel.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? cleanModel
        guard let url = URL(string: "https://generativelanguage.googleapis.com/v1beta/models/\(encoded):generateContent") else {
            throw EnhanceError.httpError(0, "Modelo Gemini inválido: \(model)")
        }

        var useNativeTools = true
        var activeSystem = system
        var contents: [[String: Any]] = history.map { item in
            [
                "role": item.role == "assistant" ? "model" : "user",
                "parts": [["text": item.text]],
            ]
        }
        contents.append(["role": "user", "parts": [["text": question]]])

        let geminiTools = [["functionDeclarations": Self.geminiFunctionDeclarations(from: tools)]]
        var toolsUsed: [String] = []

        for step in 0..<Self.maxSteps {
            try Task.checkCancellation()
            var body: [String: Any] = [
                "systemInstruction": ["parts": [["text": activeSystem]]],
                "contents": contents,
                "generationConfig": [
                    "temperature": 0.2,
                    "maxOutputTokens": 2048,
                ],
            ]
            if useNativeTools {
                body["tools"] = geminiTools
            }

            var req = URLRequest(url: url)
            req.httpMethod = "POST"
            req.timeoutInterval = 180
            req.setValue(key, forHTTPHeaderField: "x-goog-api-key")
            req.setValue("application/json", forHTTPHeaderField: "Content-Type")
            req.httpBody = try JSONSerialization.data(withJSONObject: body)

            let (data, resp) = try await URLSession.shared.data(for: req)
            let code = (resp as? HTTPURLResponse)?.statusCode ?? 0

            if !(200..<300).contains(code) {
                if useNativeTools && code == 400 && step == 0 {
                    useNativeTools = false
                    activeSystem = system + "\n\n" + Self.reactToolInstructions(from: tools)
                    continue
                }
                throw EnhanceError.httpError(code, Enhancer.errorMessage(from: data))
            }

            let parsed = try Self.parseGeminiTurn(from: data)
            switch parsed {
            case .toolCalls(let rawContent, let calls):
                contents.append(rawContent)
                var responseParts: [[String: Any]] = []
                for call in calls {
                    recordTool(call.name, into: &toolsUsed, notify: onToolActivity)
                    let result = await executeMCPTool(name: call.name, arguments: call.arguments)
                    responseParts.append([
                        "functionResponse": [
                            "name": call.name,
                            "response": ["result": result],
                        ]
                    ])
                }
                contents.append(["role": "user", "parts": responseParts])

            case .finalAnswer(let text):
                if let fallbackCall = Self.parseFallbackToolCall(from: text) {
                    recordTool(fallbackCall.name, into: &toolsUsed, notify: onToolActivity)
                    let result = await executeMCPTool(name: fallbackCall.name, arguments: fallbackCall.arguments)
                    contents.append(["role": "model", "parts": [["text": text]]])
                    contents.append(["role": "user", "parts": [["text": Self.toolObservationPrompt(name: fallbackCall.name, result: result)]]])
                    continue
                }
                return (text, toolsUsed)
            }
        }

        throw EnhanceError.httpError(0, "Limite de consultas às ferramentas atingido antes da resposta final.")
    }

    // MARK: - Anthropic Native Loop

    private func runAnthropicLoop(
        key: String,
        model: String,
        system: String,
        tools: [MCPTool],
        history: [AssistantMessage],
        question: String,
        onToolActivity: (@MainActor (String) -> Void)?
    ) async throws -> (answer: String, toolsUsed: [String]) {
        let url = URL(string: "https://api.anthropic.com/v1/messages")!
        var messages: [[String: Any]] = history.map { item in
            ["role": item.role == "assistant" ? "assistant" : "user", "content": item.text]
        }
        messages.append(["role": "user", "content": question])

        let anthropicTools = Self.anthropicToolSchemas(from: tools)
        var toolsUsed: [String] = []

        for _ in 0..<Self.maxSteps {
            try Task.checkCancellation()
            let body: [String: Any] = [
                "model": model,
                "max_tokens": 2048,
                "system": system,
                "tools": anthropicTools,
                "messages": messages,
            ]
            var req = URLRequest(url: url)
            req.httpMethod = "POST"
            req.timeoutInterval = 180
            req.setValue(key, forHTTPHeaderField: "x-api-key")
            req.setValue("2023-06-01", forHTTPHeaderField: "anthropic-version")
            req.setValue("application/json", forHTTPHeaderField: "Content-Type")
            req.httpBody = try JSONSerialization.data(withJSONObject: body)

            let (data, resp) = try await URLSession.shared.data(for: req)
            let code = (resp as? HTTPURLResponse)?.statusCode ?? 0
            guard (200..<300).contains(code) else {
                throw EnhanceError.httpError(code, Enhancer.errorMessage(from: data))
            }

            let parsed = try Self.parseAnthropicTurn(from: data)
            switch parsed {
            case .toolCalls(let rawAssistantMsg, let calls):
                messages.append(rawAssistantMsg)
                var toolResults: [[String: Any]] = []
                for call in calls {
                    try Task.checkCancellation()
                    recordTool(call.name, into: &toolsUsed, notify: onToolActivity)
                    let (text, isErr) = await mcpService.invokeTool(name: call.name, arguments: call.arguments)
                    toolResults.append([
                        "type": "tool_result",
                        "tool_use_id": call.id ?? call.name,
                        "content": Self.truncateToolOutput(text),
                        "is_error": isErr,
                    ])
                }
                messages.append(["role": "user", "content": toolResults])

            case .finalAnswer(let text):
                return (text, toolsUsed)
            }
        }

        throw EnhanceError.httpError(0, "Limite de consultas às ferramentas atingido antes da resposta final.")
    }

    // MARK: - Ollama Native Loop + JSON Fallback

    private func runOllamaLoop(
        baseURL: String,
        model: String,
        system: String,
        tools: [MCPTool],
        history: [AssistantMessage],
        question: String,
        onToolActivity: (@MainActor (String) -> Void)?
    ) async throws -> (answer: String, toolsUsed: [String]) {
        var chosenModel = model
        if chosenModel.isEmpty {
            let installed = await Enhancer.fetchOllamaModels(baseURL: baseURL)
            guard let first = installed.first else {
                throw EnhanceError.httpError(0, "Ollama não está rodando ou não possui modelos instalados.")
            }
            chosenModel = first
        }
        guard let url = URL(string: "\(baseURL)/api/chat") else {
            throw EnhanceError.httpError(0, "URL do Ollama inválida")
        }

        var useNativeTools = true
        var includeThinkFlag = true
        var messages: [[String: Any]] = [["role": "system", "content": system]]
        for item in history {
            messages.append(["role": item.role == "assistant" ? "assistant" : "user", "content": item.text])
        }
        messages.append(["role": "user", "content": question])

        let ollamaTools = Self.openAIToolSchemas(from: tools)
        var toolsUsed: [String] = []

        for step in 0..<Self.maxSteps {
            try Task.checkCancellation()
            var body: [String: Any] = [
                "model": chosenModel,
                "messages": messages,
                "stream": false,
                "options": ["temperature": 0.2, "num_ctx": 16384],
            ]
            if includeThinkFlag { body["think"] = false }
            if useNativeTools { body["tools"] = ollamaTools }

            var req = URLRequest(url: url)
            req.httpMethod = "POST"
            req.timeoutInterval = 300
            req.setValue("application/json", forHTTPHeaderField: "Content-Type")
            req.httpBody = try JSONSerialization.data(withJSONObject: body)

            let (data, resp) = try await URLSession.shared.data(for: req)
            let code = (resp as? HTTPURLResponse)?.statusCode ?? 0

            if !(200..<300).contains(code) {
                if code == 400 && step == 0 {
                    if includeThinkFlag {
                        includeThinkFlag = false
                        continue
                    }
                    if useNativeTools {
                        useNativeTools = false
                        messages[0] = ["role": "system", "content": system + "\n\n" + Self.reactToolInstructions(from: tools)]
                        continue
                    }
                }
                throw EnhanceError.httpError(code, Enhancer.errorMessage(from: data))
            }

            let parsed = try Self.parseOllamaTurn(from: data)
            switch parsed {
            case .toolCalls(let rawMsg, let calls):
                messages.append(rawMsg)
                for call in calls {
                    recordTool(call.name, into: &toolsUsed, notify: onToolActivity)
                    let result = await executeMCPTool(name: call.name, arguments: call.arguments)
                    messages.append([
                        "role": "tool",
                        "content": result,
                    ])
                }

            case .finalAnswer(let text):
                if let fallbackCall = Self.parseFallbackToolCall(from: text) {
                    recordTool(fallbackCall.name, into: &toolsUsed, notify: onToolActivity)
                    let result = await executeMCPTool(name: fallbackCall.name, arguments: fallbackCall.arguments)
                    messages.append(["role": "assistant", "content": text])
                    messages.append(["role": "user", "content": Self.toolObservationPrompt(name: fallbackCall.name, result: result)])
                    continue
                }
                return (text, toolsUsed)
            }
        }

        throw EnhanceError.httpError(0, "Limite de consultas às ferramentas atingido antes da resposta final.")
    }

    // MARK: - Execution Helpers

    private func recordTool(_ name: String, into toolsUsed: inout [String], notify: (@MainActor (String) -> Void)?) {
        if !toolsUsed.contains(name) {
            toolsUsed.append(name)
        }
        notify?(name)
    }

    private func executeMCPTool(name: String, arguments: [String: Any]) async -> String {
        guard !Task.isCancelled else { return "Consulta interrompida." }
        let (text, isError) = await mcpService.invokeTool(name: name, arguments: arguments)
        let clipped = Self.truncateToolOutput(text)
        return isError ? "ERRO ao executar \(name): \(clipped)" : clipped
    }

    nonisolated static func truncateToolOutput(_ text: String, maxChars: Int = maxToolOutputChars) -> String {
        guard text.count > maxChars else { return text }
        let suffix = "\n\n[... conteúdo truncado para caber no contexto ...]"
        return String(text.prefix(max(0, maxChars - suffix.count))) + suffix
    }

    // MARK: - Schema Builders

    nonisolated static func openAIToolSchemas(from tools: [MCPTool]) -> [[String: Any]] {
        tools.map { tool in
            [
                "type": "function",
                "function": [
                    "name": tool.name,
                    "description": tool.description,
                    "parameters": plainJSONObject(from: tool.inputSchema),
                ],
            ]
        }
    }

    nonisolated static func geminiFunctionDeclarations(from tools: [MCPTool]) -> [[String: Any]] {
        tools.map { tool in
            var decl: [String: Any] = [
                "name": tool.name,
                "description": tool.description,
            ]
            var params = plainJSONObject(from: tool.inputSchema)
            if let props = params["properties"] as? [String: Any], props.isEmpty {
                params.removeValue(forKey: "properties")
            }
            decl["parameters"] = params
            return decl
        }
    }

    nonisolated static func anthropicToolSchemas(from tools: [MCPTool]) -> [[String: Any]] {
        tools.map { tool in
            [
                "name": tool.name,
                "description": tool.description,
                "input_schema": plainJSONObject(from: tool.inputSchema),
            ]
        }
    }

    nonisolated static func plainJSONObject(from schema: AnyCodable) -> [String: Any] {
        plainJSONValue(schema) as? [String: Any] ?? [:]
    }

    private nonisolated static func plainJSONValue(_ codable: AnyCodable) -> Any {
        if let dict = codable.dictionaryValue {
            return dict.mapValues { plainJSONValue($0) }
        }
        if let arr = codable.arrayValue {
            return arr.map { plainJSONValue($0) }
        }
        return codable.value
    }

    // MARK: - Response Parsers

    nonisolated static func parseOpenAIStyleTurn(from data: Data) throws -> AssistantTurnOutput {
        if let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
           let choices = json["choices"] as? [[String: Any]],
           let msg = choices.first?["message"] as? [String: Any] {
            if let rawCalls = msg["tool_calls"] as? [[String: Any]], !rawCalls.isEmpty {
                let calls = rawCalls.compactMap { entry -> ParsedToolCall? in
                    guard let fn = entry["function"] as? [String: Any],
                          let name = fn["name"] as? String else { return nil }
                    let args: [String: Any]
                    if let argStr = fn["arguments"] as? String {
                        args = decodeJSONObject(from: argStr)
                    } else if let argDict = fn["arguments"] as? [String: Any] {
                        args = argDict
                    } else {
                        args = [:]
                    }
                    return ParsedToolCall(id: entry["id"] as? String, name: name, arguments: args)
                }
                if !calls.isEmpty {
                    return .toolCalls(rawMessage: msg, calls: calls)
                }
            }
            if let content = msg["content"] as? String {
                let cleaned = Enhancer.stripThink(content)
                if !cleaned.isEmpty {
                    return .finalAnswer(cleaned)
                }
            }
        }
        if let fallbackText = Enhancer.extractOpenAIStyleContent(from: data) {
            let cleaned = Enhancer.stripThink(fallbackText)
            if !cleaned.isEmpty {
                return .finalAnswer(cleaned)
            }
        }
        throw EnhanceError.emptyResponse
    }

    nonisolated static func parseGeminiTurn(from data: Data) throws -> AssistantTurnOutput {
        guard let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let candidates = json["candidates"] as? [[String: Any]],
              let content = candidates.first?["content"] as? [String: Any],
              let parts = content["parts"] as? [[String: Any]] else {
            throw EnhanceError.emptyResponse
        }

        let calls = parts.compactMap { part -> ParsedToolCall? in
            guard let fc = part["functionCall"] as? [String: Any],
                  let name = fc["name"] as? String else { return nil }
            let args = fc["args"] as? [String: Any] ?? [:]
            return ParsedToolCall(id: nil, name: name, arguments: args)
        }
        if !calls.isEmpty {
            var rawModelContent = content
            rawModelContent["role"] = "model"
            return .toolCalls(rawMessage: rawModelContent, calls: calls)
        }

        let text = Enhancer.stripThink(parts.compactMap { $0["text"] as? String }.joined())
        guard !text.isEmpty else { throw EnhanceError.emptyResponse }
        return .finalAnswer(text)
    }

    nonisolated static func parseAnthropicTurn(from data: Data) throws -> AssistantTurnOutput {
        guard let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let blocks = json["content"] as? [[String: Any]] else {
            throw EnhanceError.emptyResponse
        }

        let calls = blocks.compactMap { block -> ParsedToolCall? in
            guard (block["type"] as? String) == "tool_use",
                  let name = block["name"] as? String else { return nil }
            let input = block["input"] as? [String: Any] ?? [:]
            return ParsedToolCall(id: block["id"] as? String, name: name, arguments: input)
        }
        if !calls.isEmpty {
            return .toolCalls(rawMessage: ["role": "assistant", "content": blocks], calls: calls)
        }

        let text = blocks
            .filter { ($0["type"] as? String) == "text" }
            .compactMap { $0["text"] as? String }
            .joined()
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { throw EnhanceError.emptyResponse }
        return .finalAnswer(text)
    }

    nonisolated static func parseOllamaTurn(from data: Data) throws -> AssistantTurnOutput {
        guard let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let msg = json["message"] as? [String: Any] else {
            throw EnhanceError.emptyResponse
        }
        if let rawCalls = msg["tool_calls"] as? [[String: Any]], !rawCalls.isEmpty {
            let calls = rawCalls.compactMap { entry -> ParsedToolCall? in
                guard let fn = entry["function"] as? [String: Any],
                      let name = fn["name"] as? String else { return nil }
                let args: [String: Any]
                if let argDict = fn["arguments"] as? [String: Any] {
                    args = argDict
                } else if let argStr = fn["arguments"] as? String {
                    args = decodeJSONObject(from: argStr)
                } else {
                    args = [:]
                }
                return ParsedToolCall(id: entry["id"] as? String, name: name, arguments: args)
            }
            if !calls.isEmpty {
                return .toolCalls(rawMessage: msg, calls: calls)
            }
        }
        if let content = msg["content"] as? String {
            let cleaned = Enhancer.stripThink(content)
            if !cleaned.isEmpty {
                return .finalAnswer(cleaned)
            }
        }
        throw EnhanceError.emptyResponse
    }

    // MARK: - ReAct Fallback & Prompts

    nonisolated static func parseFallbackToolCall(from text: String) -> ParsedToolCall? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        let candidates: [String] = [
            trimmed,
            extractFencedJSON(from: trimmed),
        ].compactMap { $0 }

        for candidate in candidates {
            let obj = decodeJSONObject(from: candidate)
            if let toolName = obj["tool"] as? String, !toolName.isEmpty {
                let args = obj["arguments"] as? [String: Any] ?? [:]
                return ParsedToolCall(id: nil, name: toolName, arguments: args)
            }
        }
        return nil
    }

    private nonisolated static func extractFencedJSON(from text: String) -> String? {
        guard let start = text.range(of: "```"),
              let lineEnd = text.range(of: "\n", range: start.upperBound..<text.endIndex),
              let end = text.range(of: "```", range: lineEnd.upperBound..<text.endIndex) else {
            return nil
        }
        return String(text[lineEnd.upperBound..<end.lowerBound]).trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private nonisolated static func decodeJSONObject(from str: String) -> [String: Any] {
        guard let data = str.data(using: .utf8),
              let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            return [:]
        }
        return obj
    }

    private nonisolated static func formattedNow() -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "pt_BR")
        f.dateStyle = .full
        f.timeStyle = .short
        return f.string(from: Date())
    }

    nonisolated static func systemPrompt(currentDateText: String) -> String {
        """
        Você é o Assistente do AnotAI para macOS, com acesso às ferramentas MCP da biblioteca de reuniões do usuário.
        Data e hora atual: \(currentDateText).

        Regras de operação:
        - Use as ferramentas MCP para consultar reuniões, buscar tópicos em transcrições/notas, listar categorias/templates, criar ou editar notas/categorias, gerar resumos e controlar ou consultar a gravação ao vivo.
        - Quando o usuário perguntar sobre múltiplas reuniões (ex.: "minhas últimas 13 reuniões e sobre o que foram"), chame primeiro `list_meetings` com `limit` adequado e, se precisar de mais detalhes sobre reuniões específicas que não tenham resumo suficiente em `notes_preview`, use `get_meeting` (preferindo `include_transcript: false` inicialmente se houver muitos itens, ou `true` quando precisar da transcrição).
        - Nunca invente reuniões, datas, participantes ou decisões que não tenham retornado das ferramentas.
        - Para ações destrutivas (como `delete_meeting` ou `stop_recording`), só execute se o usuário tiver pedido explicitamente; caso haja dúvida, peça confirmação antes.
        - Responda sempre em português brasileiro, em Markdown claro, organizado e objetivo.
        """
    }

    nonisolated static func reactToolInstructions(from tools: [MCPTool]) -> String {
        let toolList = tools.map { "- \($0.name): \($0.description)" }.joined(separator: "\n")
        return """
        Quando precisar executar uma ferramenta MCP antes de responder ao usuário, responda APENAS com um objeto JSON neste formato exato:
        {"tool": "nome_da_ferramenta", "arguments": {"chave": "valor"}}

        Ferramentas disponíveis:
        \(toolList)
        """
    }

    private nonisolated static func toolObservationPrompt(name: String, result: String) -> String {
        "Resultado da ferramenta MCP `\(name)`:\n\n\(result)\n\nUse esse resultado para continuar respondendo ou acione outra ferramenta se necessário."
    }
}
