# Design Spec: Assistente Geral MCP, Limpeza do Menu, Visualizador de Áudio Fixo e Novo Ícone

## Escopo
1. **Menu `+ Nova reunião` (`⋯`):** remover o item `"Nova nota sem áudio"` de `SidebarView.swift`, mantendo `"Gravar em categoria"`, `"Gravar somente microfone"` e `"Verificar permissões…"`.
2. **Aba de Chat Geral com Agente MCP (`Opção A` + `Leitura + escrita` + `Abordagem 1`):**
   - Item fixo **Assistente IA** na barra lateral (`SidebarView.swift`) abaixo do campo de busca, abrindo `AssistantChatView` no painel principal (`ContentView.swift`) de forma independente da reunião selecionada.
   - Novo agente `MCPAssistant` conectado diretamente ao `MCPService` em memória (sem depender do servidor HTTP estar ligado) com acesso às 15 ferramentas de leitura e escrita (`list_meetings`, `get_meeting`, `search_meetings`, `create_meeting`, `update_notes`, `set_enhanced_notes`, `enhance_meeting`, `delete_meeting`, `list_categories`, `create_category`, `list_templates`, `get_recording_status`, `start_recording`, `stop_recording`, `get_live_transcript`).
   - Utiliza as mesmas chaves/modelos configurados pelo usuário em `AppSettings` / `Enhancer` (Groq, Google Gemini, OpenAI e compatíveis, Anthropic Claude e Ollama local, incluindo modo Automático e rotação de chaves via `KeyRotator`).
   - Loop agêntico (máx. 8 iterações) via **function calling nativo** nos 4 formatos de API (OpenAI/Groq/Ollama `tools`, Gemini `functionDeclarations`, Anthropic `tool_use`), com **fallback automático ReAct em JSON** quando um endpoint personalizado ou modelo local rejeitar `tools` (HTTP 400).
   - Exibe badges discretos com as ferramentas MCP acionadas em cada resposta e sugestões rápidas de consulta.
3. **Visualizador de áudio em posições fixas (`AudioSourceMeter.swift`):**
   - Mantém `AudioLevelHistory` para captura e decaimento por inatividade sem quebrar os testes existentes.
   - Substitui a onda sequencial (direita para esquerda) por barras verticais em **posições fixas** (`16` barras no `RecordBar`, `9` barras no pin flutuante), crescendo e diminuindo verticalmente a partir do centro conforme a energia atual do microfone e do áudio do sistema — estilo iOS Voice Memos / equalizador clássico.
4. **Novo ícone do app (`Support/AppIcon.svg` + `Support/AppIcon.icns`):**
   - Redesenho minimalista geométrico em `Support/AppIcon.svg` remetendo diretamente a **anotações** (folha/bloco de notas limpo) aliado a pulso de áudio discreto, preservando estritamente a identidade cromática do projeto (`#000000`, `#FFFFFF`, `#164194`) sem gradientes nem ornamentos artificiais.
