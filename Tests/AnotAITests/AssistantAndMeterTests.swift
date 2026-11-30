import Testing
import Foundation
@testable import AnotAI

@Suite(.serialized)
struct AssistantAndMeterTests {
    @MainActor
    private func makeTempLibrary() throws -> (root: URL, store: MeetingStore) {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("anotai-assistant-test-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        let store = MeetingStore(baseDir: root)
        return (root, store)
    }

    @MainActor
    @Test func mcpServiceInvokeToolSupportsReadAndWriteRoundTrip() async throws {
        let (root, store) = try makeTempLibrary()
        defer { try? FileManager.default.removeItem(at: root) }

        let settings = AppSettings()
        let service = MCPService(store: store, settings: settings, recorder: nil)

        // Write: create_category & create_meeting
        let catResult = await service.invokeTool(name: "create_category", arguments: ["name": "Produto"])
        #expect(!catResult.isError)
        #expect(catResult.text.contains("Produto"))

        let created = await service.invokeTool(
            name: "create_meeting",
            arguments: [
                "title": "Planejamento Q1",
                "notes": "Definir roadmap",
                "category": "Produto",
            ]
        )
        #expect(!created.isError)
        #expect(created.text.contains("Planejamento Q1"))

        let createdID = try #require(store.meetings.first?.id.uuidString)

        // Write: update_notes (append)
        let updated = await service.invokeTool(
            name: "update_notes",
            arguments: [
                "id": createdID,
                "notes": "Revisar métricas",
                "append": true,
            ]
        )
        #expect(!updated.isError)

        // Read: list_meetings & search_meetings
        let listed = await service.invokeTool(name: "list_meetings", arguments: ["limit": 13])
        #expect(!listed.isError)
        #expect(listed.text.contains("Planejamento Q1"))
        #expect(listed.text.contains("Produto"))

        let searched = await service.invokeTool(name: "search_meetings", arguments: ["query": "métricas"])
        #expect(!searched.isError)
        #expect(searched.text.contains(createdID))
    }

    @Test func parsesOpenAIAndGroqNativeToolCalls() throws {
        let payload: [String: Any] = [
            "choices": [[
                "message": [
                    "role": "assistant",
                    "content": NSNull(),
                    "tool_calls": [[
                        "id": "call_123",
                        "type": "function",
                        "function": [
                            "name": "list_meetings",
                            "arguments": "{\"limit\":13}",
                        ],
                    ]],
                ],
            ]],
        ]
        let data = try JSONSerialization.data(withJSONObject: payload)
        let output = try MCPAssistant.parseOpenAIStyleTurn(from: data)
        if case .toolCalls(_, let calls) = output {
            #expect(calls.count == 1)
            #expect(calls[0].id == "call_123")
            #expect(calls[0].name == "list_meetings")
            #expect(calls[0].arguments["limit"] as? Int == 13)
        } else {
            Issue.record("Expected .toolCalls for OpenAI payload")
        }
    }

    @Test func parsesGeminiFunctionCallsAndOmitsEmptyPropertiesInSchema() throws {
        let zeroArgTool = MCPTool(
            name: "list_categories",
            description: "Lista categorias.",
            inputSchema: [
                "type": "object",
                "properties": [:],
            ]
        )
        let declarations = MCPAssistant.geminiFunctionDeclarations(from: [zeroArgTool])
        let params = declarations.first?["parameters"] as? [String: Any]
        #expect(params?["properties"] == nil)

        let payload: [String: Any] = [
            "candidates": [[
                "content": [
                    "parts": [[
                        "functionCall": [
                            "name": "get_meeting",
                            "args": ["title": "Planejamento Q1"],
                        ],
                    ]],
                ],
            ]],
        ]
        let data = try JSONSerialization.data(withJSONObject: payload)
        let output = try MCPAssistant.parseGeminiTurn(from: data)
        if case .toolCalls(let rawMsg, let calls) = output {
            #expect((rawMsg["role"] as? String) == "model")
            #expect(calls.count == 1)
            #expect(calls[0].name == "get_meeting")
            #expect(calls[0].arguments["title"] as? String == "Planejamento Q1")
        } else {
            Issue.record("Expected .toolCalls for Gemini payload")
        }
    }

    @Test func parsesAnthropicToolUseBlocks() throws {
        let payload: [String: Any] = [
            "content": [
                ["type": "text", "text": "Vou consultar suas reuniões."],
                [
                    "type": "tool_use",
                    "id": "toolu_01",
                    "name": "search_meetings",
                    "input": ["query": "orçamento"],
                ],
            ],
        ]
        let data = try JSONSerialization.data(withJSONObject: payload)
        let output = try MCPAssistant.parseAnthropicTurn(from: data)
        if case .toolCalls(_, let calls) = output {
            #expect(calls.count == 1)
            #expect(calls[0].id == "toolu_01")
            #expect(calls[0].name == "search_meetings")
            #expect(calls[0].arguments["query"] as? String == "orçamento")
        } else {
            Issue.record("Expected .toolCalls for Anthropic payload")
        }
    }

    @Test func parsesOllamaDictionaryToolCallsAndReactJSONFallback() throws {
        let ollamaPayload: [String: Any] = [
            "message": [
                "role": "assistant",
                "content": "",
                "tool_calls": [[
                    "function": [
                        "name": "list_meetings",
                        "arguments": ["limit": 5],
                    ],
                ]],
            ],
        ]
        let data = try JSONSerialization.data(withJSONObject: ollamaPayload)
        let output = try MCPAssistant.parseOllamaTurn(from: data)
        if case .toolCalls(_, let calls) = output {
            #expect(calls.count == 1)
            #expect(calls[0].name == "list_meetings")
            #expect(calls[0].arguments["limit"] as? Int == 5)
        } else {
            Issue.record("Expected .toolCalls for Ollama payload")
        }

        let fenced = """
        ```json
        {"tool": "list_categories", "arguments": {}}
        ```
        """
        let fallback = MCPAssistant.parseFallbackToolCall(from: fenced)
        #expect(fallback?.name == "list_categories")

        #expect(MCPAssistant.parseFallbackToolCall(from: "Aqui está o resumo final em texto.") == nil)
    }

    @Test func truncateToolOutputCapsLargePayloadsCleanly() {
        let huge = String(repeating: "a", count: 500)
        let clipped = MCPAssistant.truncateToolOutput(huge, maxChars: 120)
        #expect(clipped.count <= 120)
        #expect(clipped.contains("truncado"))
    }

    @Test func fixedEqualizerMeterRespondsImmediatelyWithoutScrolling() {
        let silence = [Float](repeating: 0, count: AudioLevelHistory.capacity)
        let silentBars = AudioSourceMeter.equalizerBarLevels(from: silence, barCount: 16)
        #expect(silentBars.count == 16)
        #expect(silentBars.allSatisfy { $0 == 0 })

        // Even with only the latest sample active (no 28-sample history), all fixed bars respond immediately.
        var quietHistory = silence
        quietHistory[quietHistory.count - 1] = 0.08
        let quietBars = AudioSourceMeter.equalizerBarLevels(from: quietHistory, barCount: 16)

        var loudHistory = silence
        loudHistory[loudHistory.count - 1] = 0.85
        let loudBars = AudioSourceMeter.equalizerBarLevels(from: loudHistory, barCount: 16)

        #expect(quietBars.count == 16)
        #expect(loudBars.count == 16)
        #expect(quietBars.allSatisfy { $0 > 0 })
        #expect(loudBars.reduce(0, +) > quietBars.reduce(0, +))

        let compactBars = AudioSourceMeter.equalizerBarLevels(from: loudHistory, barCount: 9)
        #expect(compactBars.count == 9)
        #expect(compactBars.allSatisfy { $0 > 0 && $0 <= 1 })
    }
}
