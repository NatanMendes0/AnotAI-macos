# Implementation Plan: Assistente Geral MCP, Limpeza do Menu, Visualizador Fixo e Ícone

## Tarefas
1. **Exposição em memória do `MCPService` (`Sources/AnotAI/MCP/MCPService.swift`)**
   - Adicionar método `invokeTool(name:argumentsJSON:)` reutilizando exatamente o fluxo de `handleToolCall` com `beginLibraryWork()`/`endLibraryWork()`.
   - Garantir helper para exportar esquemas das 15 ferramentas no formato compatível com o agente.

2. **Motor agêntico multi-provedor (`Sources/AnotAI/Enhance/Enhancer.swift` & `MCPAssistant.swift`)**
   - Implementar `MCPAssistantMessage` (`role`, `text`, `toolsUsed`, `date`), `MCPToolCallRequest`, parser de chamadas nativas + parser ReAct JSON de fallback (`parseFallbackToolCall`).
   - Implementar suporte nativo a `tools` em `Enhancer` para OpenAI/Groq, Gemini, Anthropic e Ollama com fallback automático quando o endpoint/modelo não aceitar `tools`.
   - Limitar número máximo de turnos de ferramentas (`maxSteps = 8`) e tamanho de payload de retorno por ferramenta para manter contexto seguro.

3. **UI da aba Assistente Geral e remoção do menu (`SidebarView.swift`, `ContentView.swift`, `AskView.swift`, `AssistantChatView.swift`)**
   - Remover `"Nova nota sem áudio"` de `SidebarView.swift`.
   - Adicionar estado `showingAssistant` entre `ContentView` e `SidebarView`, com botão **Assistente IA** na barra lateral.
   - Reaproveitar `ChatBubble` de `AskView.swift` (tornar `internal`) em `AssistantChatView.swift`, incluindo chips de sugestão, lista de ferramentas consultadas por resposta, botão "Limpar" e suporte completo a `uiScale`.

4. **Visualizador de áudio em posições fixas (`Sources/AnotAI/UI/AudioSourceMeter.swift`)**
   - Implementar `AudioSourceMeter.equalizerBarHeights(from:barCount:)` mantendo posições X fixas com resposta simétrica centrada por faixa de energia e decaimento limpo no silêncio/pausa.

5. **Novo ícone de anotações (`Support/AppIcon.svg` + `make icon`)**
   - Atualizar `Support/AppIcon.svg` com geometria limpa (folha de anotações branca em quadro preto `rx="14"` com linhas de nota e barras de áudio em `#164194`), regerar `Support/AppIcon.icns` via `swift Scripts/make-icon.swift` e validar visualmente com `read_file`.

6. **Testes TDD (`Tests/AnotAITests/AssistantAndMeterTests.swift`)**
   - Testar `MCPService.invokeTool` (leitura e escrita: `list_meetings`, `search_meetings`, `create_meeting`, `update_notes`).
   - Testar `Enhancer` / `MCPAssistant` parsing (tool calls OpenAI, Gemini, Anthropic, fallback JSON, `<think>` stripping, prevenção de loops e truncamento seguro).
   - Testar `AudioSourceMeter.equalizerBarHeights` (silêncio, resposta imediata no último nível sem scroll, contagem fixa de barras).
   - Rodar `swift test` completo e verificar tudo verde.
