import Foundation

/// Stdio transport for Model Context Protocol (MCP).
/// Reads JSON-RPC messages line-by-line on a background reader thread and dispatches them
/// to the MainActor event loop.
/// If the main AnotAI GUI application is already running on localhost, it transparently
/// proxies requests to it so live recording control and GUI updates work seamlessly.
/// Otherwise, it operates headlessly directly against the local MeetingStore.
@MainActor
final class MCPStdioTransport {
    private let settings: AppSettings
    private var localService: MCPService?

    init(settings: AppSettings? = nil) {
        self.settings = settings ?? AppSettings()
    }

    static func run() {
        var finished = false
        let transport = MCPStdioTransport()

        let lines = AsyncStream<Data> { continuation in
            DispatchQueue.global(qos: .userInteractive).async {
                while let line = readLine() {
                    let trimmed = line.trimmingCharacters(in: .whitespacesAndNewlines)
                    if !trimmed.isEmpty { continuation.yield(Data(trimmed.utf8)) }
                }
                continuation.finish()
            }
        }

        Task { @MainActor in
            for await line in lines { await transport.handleLine(line) }
            finished = true
        }
        while !finished {
            RunLoop.main.run(mode: .default, before: Date().addingTimeInterval(0.02))
        }
    }

    private func localRequest(path: String) -> URLRequest {
        let configured = settings.mcpPort
        let port = (1...65535).contains(configured) ? configured : AppVersion.mcpPort
        var request = URLRequest(url: URL(string: "http://127.0.0.1:\(port)\(path)")!)
        let token = settings.mcpAuthToken
        if !token.isEmpty {
            request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        }
        return request
    }

    private func localServerIsAnotAI() async -> Bool {
        var request = localRequest(path: "/status")
        request.timeoutInterval = 0.4
        guard let (data, response) = try? await URLSession.shared.data(for: request),
              let http = response as? HTTPURLResponse, http.statusCode == 200 else { return false }
        return Self.isAnotAIServer(data)
    }

    nonisolated static func isAnotAIServer(_ data: Data) -> Bool {
        let status = try? JSONSerialization.jsonObject(with: data) as? [String: Any]
        return status?["bundle_id"] as? String == AppVersion.bundleID
    }

    func handleLine(_ lineData: Data) async {
        if await localServerIsAnotAI() {
            await forwardToLocalServer(lineData)
        } else {
            await handleWithLocalService(lineData)
        }
    }

    private func forwardToLocalServer(_ lineData: Data) async {
        var request = localRequest(path: "/mcp")
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = lineData

        if let (data, response) = try? await URLSession.shared.data(for: request),
           let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode),
           http.value(forHTTPHeaderField: "X-AnotAI-Bundle-ID") == AppVersion.bundleID {
            if !data.isEmpty { writeToStdout(data) }
            return
        }

        // The request may already have been executed in the app. Leave retrying to the client.
        guard let message = try? JSONDecoder().decode(JSONRPCRequest.self, from: lineData),
              let id = message.id,
              let data = try? JSONEncoder().encode(JSONRPCResponse(
                id: id, error: .internalError("Não foi possível confirmar a resposta do AnotAI. Confira se a operação foi concluída antes de tentar novamente.")
              )) else { return }
        writeToStdout(data)
    }

    private func handleWithLocalService(_ lineData: Data) async {
        if localService == nil {
            localService = MCPService(headlessWith: settings)
        }

        guard let service = self.localService else { return }
        let respData = await service.handle(data: lineData)
        if !respData.isEmpty {
            writeToStdout(respData)
        }
    }

    private func writeToStdout(_ data: Data) {
        FileHandle.standardOutput.write(data)
        FileHandle.standardOutput.write(Data([0x0A])) // '\n'
    }
}
