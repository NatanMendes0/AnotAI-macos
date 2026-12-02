# Changelog

Todas as mudanças notáveis de cada versão do AnotAI para macOS são documentadas aqui e publicadas automaticamente nas Releases do GitHub.

## v1.7.9

- **Perguntar à IA** aparece à esquerda de **Transcrição** no painel direito.
- O atalho **O que aconteceu nos últimos 5 min?** consulta a transcrição dos cinco minutos mais recentes. Na aba **Prompts rápidos** das Configurações, é possível criar, editar e excluir atalhos.
- O menu da reunião agrupa as ações de abrir a pasta e excluir a reunião. A retranscrição fica disponível na aba **Transcrição**.
- Os cabeçalhos da reunião e a área de envio de perguntas têm cantos retos nas junções com o conteúdo.
- O painel de conversas e a área de envio do Assistente IA também têm cantos retos nas junções internas.
- O ícone da barra lateral é preparado para a escala de cada tela, preservando os detalhes em monitores 1×.
- Ao abrir o app após encerrá-lo por completo, ele inicia na tela **Antes de gravar**. Fechar só a janela preserva a navegação da sessão.

## v1.7.8

- Na aba **Resumo por IA**, copie o resumo em Markdown. Nas duas abas de IA, uma linha separa a ação de cópia do conteúdo.
- **Exportar** abre diretamente a janela para salvar a reunião completa em Markdown.
- **Retomar gravação** continua uma reunião finalizada, preservando o áudio anterior e a sequência dos tempos na transcrição.
- A barra flutuante e o painel de anotações rápidas somem quando uma janela do anotAI recebe foco.
- Os botões de gravação e das abas de IA têm altura, tipografia e espaçamento consistentes.

## v1.7.6

- Respostas do assistente geral e do chat da reunião aparecem com fade e deslocamento suave de 300 ms, respeitando Reduzir Movimento.

- Assistente geral com conversas persistentes, busca, rascunhos individuais e criação de novos assuntos com `⇧⌘N`.
- Chat com largura de leitura limitada, respostas copiáveis, cancelamento e recuperação de falhas. Tabelas e código não alargam a conversa.
- Histórico acompanha a migração da biblioteca, preservando versões em conflito nos backups.
- Novo ícone de notas gerado com Icon Design e ImageGen, integrado ao app, à barra lateral e à tela inicial.
- Janela de permissões com altura definida, conteúdo rolável e botão Concluir sempre visível.
- `make install` verifica a cópia antes de substituir o aplicativo instalado e remove o bundle temporário, mantendo uma única instalação.

## v1.7.0

### Português

- Janela principal em estilo bento, com painéis arredondados e uma paleta em preto, branco e azul-escuro. O AnotAI também ganhou um novo ícone.
- O painel direito reúne **Transcrição** e **Perguntar à IA** em abas. Arraste o divisor para ajustar a largura. O chat tem histórico rolável e preserva o rascunho ao trocar de aba.
- A tela inicial mostra as fontes de áudio, o modo de transcrição e a pasta de destino antes da gravação. O aviso de captura respeita a opção de gravar somente o microfone.
- O menu **Exportar** reúne as ações de copiar Markdown e salvar o Resumo por IA com a transcrição.

### English

- The main window uses a bento layout with rounded panels and a black, white, and dark blue palette. AnotAI also has a new app icon.
- The right panel has **Transcript** and **Ask AI** tabs. Drag the divider to adjust its width. Chat history scrolls, and unsent drafts stay in place when switching tabs.
- Before recording, the home screen shows the audio sources, transcription mode, and destination folder. The recording notice reflects microphone-only capture when selected.
- The **Export** menu groups the actions for copying Markdown and saving meeting notes with the transcript.

## v1.6.1

### Português

- Primeira release do AnotAI no GitHub, com novo ícone e escolha da pasta de gravações.
- O checklist inicial se concentra nas permissões da gravação. O Whisper local pode ser configurado em Transcrição.
- A aba **Prompt para Resumo por IA** copia o prompt, as notas e a transcrição para colar na IA de sua preferência.

### English

- First AnotAI release on GitHub, with a new icon and a recording folder picker.
- The setup checklist focuses on recording permissions. Local Whisper can be configured under Transcription.
- The **Generate minutes with any AI** tab copies the prompt, notes, and transcript for use with your preferred AI.

## v1.6.0

### Português

- AnotAI para macOS, instalável lado a lado com o Muesli.
- Apresentação inicial com escolha da pasta de gravações, iCloud Drive como padrão e opção de copiar o histórico do Muesli.
- Troca de pasta com cópia da biblioteca e backup das versões em conflito.

### English

- AnotAI for macOS can be installed alongside Muesli.
- First-run setup includes a recording folder picker, an iCloud Drive default, and optional import from Muesli.
- Folder changes copy the library and back up conflicting versions.

## v1.5.1

### Português
- **Pausa e retomada de gravações:** pause a captura do microfone e do áudio do sistema e retome na mesma reunião. O tempo em pausa fica fora da duração gravada.
- **Configurações do servidor MCP:** corrigido o corte do conteúdo nas laterais da janela e adicionado um menu para selecionar o guia de conexão.
- **Status de gravação no MCP:** os clientes agora podem identificar quando uma gravação está em pausa e consultar a duração atual.

### English
- **Pause and resume recordings:** pause microphone and system audio capture and resume in the same meeting. Paused time is excluded from the recording duration.
- **MCP server settings:** fixed content clipping at the edges of the window and added a menu for selecting a connection guide.
- **MCP recording status:** clients can now detect when a recording is paused and read its current duration.

## v1.5.0

### Português
- **Servidor MCP nativo (Model Context Protocol):** integração completa com o protocolo MCP sobre `stdio` e `HTTP/SSE`, permitindo conectar ferramentas e agentes externos como Claude Desktop, Antigravity, Cursor, Gemini CLI e Codex CLI diretamente ao Muesli.
- **Conexão com Gemini Cloud e ChatGPT (Web / Custom GPTs):** suporte a endpoints HTTP com Server-Sent Events (`/sse`, `/message`), endpoints REST (`/api/...`) e especificação OpenAPI 3.0 (`/openapi.json`) com autenticação via Bearer Token, tornando simples a exposição via túnel seguro (Cloudflare Tunnel, ngrok) para modelos e agentes na nuvem.
- **Conjunto com 15 ferramentas, recursos e prompts:** suporte completo para listar, buscar e detalhar reuniões, consultar e atualizar notas e resumos aprimorados, gerenciar categorias e modelos, e controlar gravações ao vivo (`start_recording`, `stop_recording`, `get_recording_status`, `get_live_transcript`).
- **Encaminhamento inteligente via CLI (`Muesli --mcp`):** quando o aplicativo gráfico do Muesli estiver aberto, o cliente `stdio` encaminha automaticamente as requisições para a instância em execução via HTTP local, permitindo controlar a gravação ao vivo na janela; se o app estiver fechado, o servidor opera em modo headless diretamente nos arquivos locais.
- **Aba de configurações "Servidor MCP":** nova tela nas Configurações com alternador de ativação do servidor, porta customizável, geração/cópia de token de autenticação e cartões de configuração prontos para Claude Desktop, Cursor, Antigravity e túneis de nuvem.

### English
- **Native MCP Server (Model Context Protocol):** full integration with the MCP protocol over both `stdio` and `HTTP/SSE`, allowing external tools and agents such as Claude Desktop, Antigravity, Cursor, Gemini CLI, and Codex CLI to connect directly to Muesli.
- **Gemini Cloud and ChatGPT (Web / Custom GPTs) connectivity:** support for HTTP Server-Sent Events endpoints (`/sse`, `/message`), REST endpoints (`/api/...`), and an OpenAPI 3.0 specification (`/openapi.json`) with Bearer Token authentication, enabling easy integration via secure tunnels (Cloudflare Tunnel, ngrok) with cloud-hosted AI models and agents.
- **15 tools, resources, and prompts suite:** comprehensive capabilities to list, search, and inspect meetings, read and update quick notes and enhanced summaries, manage categories and templates, and control live recording sessions (`start_recording`, `stop_recording`, `get_recording_status`, `get_live_transcript`).
- **Smart CLI stdio proxying (`Muesli --mcp`):** when the Muesli GUI app is running, stdio requests automatically proxy to the active app instance via local HTTP to drive live recording in the window; if closed, it operates headlessly directly against local disk storage.
- **"MCP Server" Settings tab:** new configuration view with a server toggle, customizable port, Bearer token generator/copy controls, and 1-click ready-to-use configuration snippets for Claude Desktop, Cursor, Antigravity, and Cloud Tunnels.

## v1.4.7

### Português
- **Assinatura de código estável em builds locais:** `Scripts/build-app.sh` detecta automaticamente certificados locais (`Developer ID Application` ou `Apple Development`), preservando permissões (Microfone e Gravação de Áudio do Sistema) e acesso às Chaves entre atualizações locais (com fallback ad-hoc no CI).
- **Chaves de API consolidadas no Keychain:** todas as chaves de IA e STT passam a ser salvas em um único item (`api-keys-v1`), com migração automática dos itens antigos, evitando múltiplos prompts seguidos de senha.
- **Instalação única sem duplicatas:** `make install` move `build/Muesli.app` para `~/Applications/Muesli.app` e atualiza o registro no LaunchServices para evitar conflitos entre cópias antigas no macOS.

### English
- **Stable code signing for local builds:** `Scripts/build-app.sh` automatically detects local signing certificates (`Developer ID Application` or `Apple Development`) to preserve TCC permissions (Microphone and Screen & System Audio Recording) and Keychain ACLs across local updates (with ad-hoc fallback in CI).
- **Consolidated Keychain storage:** all AI and STT API keys are now stored in a single Keychain item (`api-keys-v1`) with automatic migration from legacy per-provider items, avoiding repeated password prompts.
- **Single canonical app installation:** `make install` moves `build/Muesli.app` to `~/Applications/Muesli.app` and refreshes LaunchServices registration to prevent conflicts with duplicate app bundles.

## v1.4.6

### Português
- **Correção no cancelamento de eco (`AUVoiceIO`):** substituído o uso de `mainMixerNode` (que falhava com erro `-10875` no macOS 27) por um `AVAudioPlayerNode` mudo conectado ao `outputNode`.
- **Estabilidade na inicialização do processamento de voz:** `MicRecorder` agora aguarda e trata a troca inicial de configuração (`AVAudioEngineConfigurationChange`) até o primeiro buffer de áudio chegar.
- **Conversão de canais discretos:** `StreamConverter` passa a mapear explicitamente o canal `0` (`channelMap = [0]`) em entradas multicanal discretas do `AUVoiceIO`, evitando áudio silencioso.
- **Reset automático de estado antigo:** migrada a flag `vpKnownBad` para `vpKnownBadV2` e adicionado aviso nas Configurações quando o processamento de voz falhar.

### English
- **Echo cancellation (`AUVoiceIO`) fix:** replaced `mainMixerNode` (which failed with `-10875` on macOS 27) with a muted `AVAudioPlayerNode` connected to `outputNode`.
- **Voice-processing bring-up resilience:** `MicRecorder` now handles the initial `AVAudioEngineConfigurationChange` and waits for the first audio buffer before adopting the engine.
- **Discrete multi-channel audio conversion:** `StreamConverter` explicitly maps channel `0` (`channelMap = [0]`) for discrete multi-channel `AUVoiceIO` inputs instead of producing silence.
- **Clean retry state:** migrated `vpKnownBad` to `vpKnownBadV2` and added a Settings status hint when voice processing fails.

## v1.4.5

### Português
- **Visual:** atualizado o ícone do aplicativo para fundo preto (`AppIcon.icns`) e alinhada a versão `1.4.5`.

### English
- **Visual:** updated the app icon to a black background (`AppIcon.icns`) and bumped the version to `1.4.5`.

## v1.4.4

### Português
- **Documentação e UI:** atualizadas capturas de tela no tema escuro no README, corrigido o fundo do `SetupSheet` e alinhada a versão `1.4.4`.

### English
- **Docs & UI:** updated dark-mode README screenshots, fixed `SetupSheet` background styling, and aligned version `1.4.4`.

## v1.3.0

### Português
- **Categorias e privacidade:** adicionada organização de reuniões por categorias e melhorias nos avisos/controles de privacidade durante gravações.

### English
- **Categories & privacy:** added meeting categories organization and improved recording privacy notices/controls.

## v1.2.2

### Português
- **Correções de janela e gravação:** corrigida a reabertura da janela principal, a abertura de Configurações e o timer de gravação.

### English
- **Window & recording fixes:** fixed reopening the main window, opening Settings, and the recording timer.

## v1.2.1

### Português
- **Compatibilidade com 9router e modelos de raciocínio:** suporte completo a `stream: false`, fallback SSE e `max_tokens`.

### English
- **9router & reasoning model compatibility:** full support for `stream: false`, SSE fallback, and `max_tokens`.

## v1.2.0

### Português
- **Transcrição na nuvem:** adicionada transcrição via API na nuvem (Groq, OpenAI e OpenRouter) com envio em lotes, suporte a múltiplas chaves e fallback automático para Whisper local.

### English
- **Cloud transcription:** added cloud STT support (Groq, OpenAI, and OpenRouter) with batch processing, multi-key rotation, and automatic local Whisper fallback.

## v1.1.0

### Português
- **Paridade visual e provedores de IA:** alinhamento visual/funcional com o Muesli Windows e suporte a Groq, Gemini, OpenAI, Anthropic, Ollama e rotação de múltiplas chaves.

### English
- **Visual parity & AI providers:** visual/functional parity with Muesli Windows plus support for Groq, Gemini, OpenAI, Anthropic, Ollama, and multi-key rotation.

## v1.0.0

### Português
- **Lançamento inicial estruturado:** suporte a PT-BR, exportação SESI/Obsidian, OpenAI/9router e pipeline de release automatizada no GitHub Actions.

### English
- **Initial structured release:** PT-BR localization, SESI/Obsidian export, OpenAI/9router support, and automated GitHub Actions release pipeline.
