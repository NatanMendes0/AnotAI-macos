# 🎙️ AnotAI para macOS

**Bloco de notas de reuniões de código aberto para macOS.** Grave seu microfone e o áudio do sistema sem precisar adicionar um bot à chamada, faça anotações rápidas, transcreva localmente ou na nuvem, gere resumos estruturados por IA e conecte seus assistentes via MCP.

> [!TIP]
> **Configuração sugerida:** use o **Whisper local** para manter a transcrição no Mac ou configure uma chave de API gratuita do **Groq** para transcrever e resumir com altíssima velocidade (`whisper-large-v3-turbo`). Para aprimorar notas e conversar com uma reunião, o AnotAI também integra **Google Gemini**, **OpenAI e compatíveis** (incluindo OpenRouter/proxies locais), **Anthropic Claude** e **Ollama local**. É possível salvar múltiplas chaves no Keychain para rotação automática entre elas.

O AnotAI continua o desenvolvimento do [Muesli 1.5.1 para macOS](https://github.com/NatanMendes0/muesli-macos/commit/1334c1251373d3e86d86861f1d0eaf3c290f5f2f) com identidade própria (`com.natanmendes.anotai`), podendo rodar lado a lado com o Muesli e importar seu histórico existente.

---

## Como funciona

```mermaid
flowchart LR
    A[🎙 Microfone\n“Eu”] -->|AVAudioEngine + cancelamento de eco| C[Divisão em trechos\n~20 s, com detecção de silêncio]
    B[🔊 Áudio do sistema\n“Outros” — Zoom, Meet etc.] -->|Captura de áudio do ScreenCaptureKit| C
    C -->|Trechos WAV mono, 16 kHz| D[Whisper local ou\nAPI de transcrição na nuvem]
    D --> E[Transcrição\ncom identificação das fontes]
    F[✍️ Notas rápidas] --> G[✨ Aprimorar]
    E --> G
    G -->|Provedor de IA escolhido| H[Resumo por IA\n+ decisões e ações]
    E --> I[💬 Perguntar\nà reunião]
```

- **Sem bot na chamada:** captura o áudio do Mac via **ScreenCaptureKit** (descartando quadros de vídeo — zero gravação de tela), funcionando com Zoom, Google Meet, Microsoft Teams, Slack, vídeos e qualquer app de áudio.
- **Separação de falantes (`Eu` vs. `Outros`):** o microfone e o áudio do sistema entram em fluxos independentes e aparecem separados por participante na transcrição.
- **Arquivos sob seu controle:** cada reunião gera uma pasta aberta com `meeting.json`, `notes.md`, `transcript.md`, `enhanced.md` e os áudios `mic.wav` / `system.wav`.

---

## Tour pelo aplicativo (prints e funcionalidades)

### 1. Janela principal, Resumo por IA e Transcrição (`Eu` / `Outros`)

![Janela principal com Resumo por IA e Transcrição](docs/screenshots/02-resumo-e-transcricao.jpg)

A interface principal adota o layout **bento** com três colunas redimensionáveis:
- **Barra lateral esquerda:** botão **+ Nova reunião** (com menu rápido **⋯** para gravar direto em uma categoria), campo de busca global e lista de **Categorias** recolhíveis/expansíveis.
- **Painel central:** cabeçalho editável da reunião, seletor de **Categoria** e **Template do Resumo**, alternância entre **Notas**, **Resumo por IA** e **Prompt para Resumo por IA**, além do menu **Exportar** e do botão **Reaprimorar**.
- **Painel direito:** exibe a **Transcrição** agrupada por falante (`Eu` para microfone e `Outros` para áudio do sistema) com marcação de tempo e botão para **Retranscrever** localmente.

---

### 2. Chat contextual — Perguntar à IA

![Chat Perguntar à IA](docs/screenshots/03-perguntar-ia.jpg)

Na aba **Perguntar à IA** do painel direito, você conversa diretamente com o contexto completo da reunião (notas + transcrição), usando atalhos como **Plano de ação** e **E-mail de follow-up** ou perguntas livres — mantendo o histórico salvo e preservando rascunhos ao alternar entre abas.

---

### 3. Tema claro, tema escuro e barra lateral organizada

![Tema claro e barra lateral expandida](docs/screenshots/12-tema-claro.jpg)

O AnotAI suporta **Tema Claro (padrão)**, **Tema Escuro** e **Automático (seguindo o macOS)** com alternância instantânea pelo botão no rodapé da barra lateral ou em **Configurações → Geral**. A barra lateral mostra duração, horário e o indicador quando o **Resumo por IA** já foi gerado.

---

### 4. Tela inicial (“Antes de gravar”) e transparência de privacidade

![Tela inicial antes de gravar](docs/screenshots/04-tela-inicial.jpg)

Ao clicar em **AnotAI** no topo da barra lateral, a tela inicial resume exatamente o que está ativo antes de iniciar uma chamada:
- **Captura:** se o app gravará microfone + áudio do sistema ou somente microfone.
- **Transcrição:** motor ativo (Whisper local ou nuvem) e se há reserva local habilitada.
- **Pasta:** destino em disco onde os arquivos serão salvos (padrão `iCloud Drive/AnotAI/meetings`).

---

### 5. Checklist inicial de permissões

![Checklist inicial de permissões do AnotAI](docs/screenshots/01-setup-permissoes.jpg)

Na configuração inicial (ou pelo menu de ajuda), o AnotAI orienta a liberação das permissões do macOS de forma direta:
- **Microfone:** registra a sua voz como `Eu`.
- **Áudio do sistema:** utiliza *Gravação de Tela e Áudio do Sistema* apenas para capturar áudio (`Outros`), sem gerar arquivo de vídeo.
- **IA opcional:** funciona mesmo sem chaves remotas configuradas.

---

### 6. Configurações — Geral, Pasta da Biblioteca e Zoom Global (`⌘+`, `⌘-`, `⌘0`)

![Configurações Gerais e Zoom](docs/screenshots/05-configuracoes-geral.jpg)

Em **Configurações → Geral**, você ajusta:
- **Tema da interface** (Claro, Escuro ou Automático) e **aprimoramento automático** ao finalizar uma gravação.
- **Pasta de gravações**, com migração segura do histórico (preservando conflitos em *Backups de migração*) e atalho para abrir no Finder.
- **Tamanho do texto e zoom (85% a 200%):** redimensiona textos e controles em todo o aplicativo, inclusive janelas e painel flutuante, via botões ou atalhos `⌘+`, `⌘-` e `⌘0`.

---

### 7. Transcrição (Whisper Local & STT na Nuvem com fallback)

![Configurações de Transcrição](docs/screenshots/07-transcricao.jpg)

Em **Configurações → Transcrição**, você escolhe entre **Whisper Local** (offline com `whisper-cli`) ou APIs de transcrição na nuvem (**Groq Whisper**, **OpenAI** ou **OpenRouter**):
- Suporta múltiplas chaves no Keychain e opção de **envio em tempo real (~12 s)** ou lotes maiores para economizar requisições.
- Permite marcar **Usar Whisper local como reserva automática (fallback)** caso a internet ou API fique indisponível.
- Gerencia e baixa modelos **ggml** direto pela interface (`tiny.en`, `base.en`, `small.en` e `large-v3-turbo`).

---

### 8. Modelos de IA (Múltiplos provedores + rotação de chaves)

![Configurações de Modelos de IA](docs/screenshots/08-modelos-ia.jpg)

Em **Configurações → Modelos de IA**, configure seus provedores para **✨ Aprimorar**, **Perguntar à IA** e títulos automáticos:
- **Automático** (tenta na ordem: Groq → Gemini → Anthropic → OpenAI → Ollama) ou provedor fixo.
- Suporte nativo a **Groq**, **Google Gemini**, **OpenAI e compatíveis** (custom Base URL, OpenRouter, proxies locais), **Anthropic Claude** e **Ollama 100% offline**.
- Todas as chaves ficam protegidas no **Keychain do macOS**, com suporte a múltiplas chaves e rotação automática em caso de *rate limit*.

---

### 9. Modelos de Notas (Templates embutidos e personalizados)

![Configurações de Modelos de Notas](docs/screenshots/09-modelos-notas.jpg)

Em **Configurações → Modelos de Notas**, além dos 6 templates padrão (**Padrão Executivo**, **1:1 / Alinhamento Individual**, **Daily / Standup**, **Alinhamento Semanal**, **Comercial / Descoberta** e **Entrevista**), você pode criar seus próprios templates definindo nome, descrição e seções personalizadas.

---

### 10. Gravação, Controle Flutuante e Cancelamento de Eco

![Configurações de Gravação e Áudio](docs/screenshots/11-gravacao.jpg)

Em **Configurações → Gravação**, controle:
- **Controle flutuante durante a gravação:** um pin arrastável que permanece visível sobre outras janelas para pausar, parar e abrir notas rápidas com salvamento automático instantâneo.
- **Áudio do sistema (ScreenCaptureKit)** e **Cancelamento de eco (Voice Processing)** para evitar vazamento das caixas de som no microfone.
- **Lembrete personalizado** e atalhos rápidos para os ajustes de privacidade do macOS.

---

### 11. Servidor MCP nativo (Stdio, HTTP/SSE, REST & OpenAPI)

![Configurações do Servidor MCP](docs/screenshots/10-servidor-mcp.jpg)

Em **Configurações → Servidor MCP**, o AnotAI expõe suas reuniões e controles de gravação via **Model Context Protocol**:
- Compatível com clientes locais via `stdio` (**Claude Desktop**, **Antigravity**, **Cursor**, **Gemini CLI**, **Codex CLI**).
- Servidor HTTP/SSE nativo na porta `4041` com suporte opcional a rede externa (`0.0.0.0`), autenticação por **Bearer Token** e esquema **OpenAPI 3.0** automático em `/openapi.json` para **ChatGPT Custom GPTs / Actions** e **Gemini Cloud** via Cloudflare Tunnel ou ngrok.

---

### 12. Atualização automática em 1 clique dentro do app

![Configurações de Atualizações](docs/screenshots/06-atualizacoes.jpg)

A partir da **v1.7.3**, quando sair uma nova release no GitHub, você atualiza com **um único clique** em **Atualizar** (banner no app) ou **Atualizar e reiniciar** em **Configurações → Atualizações**. O próprio AnotAI baixa o `.zip`, valida assinatura e bundle, substitui o `.app` de forma atômica (com backup/rollback e suporte a senha admin quando instalado em `/Applications`), limpa a quarentena e reinicia automaticamente.

---

## Instalação

### Opção 1 — Baixar a release pronta (recomendado)
1. Baixe o arquivo `anotAI-vX.X.X.zip` mais recente em [Releases](https://github.com/NatanMendes0/AnotAI-macos/releases/latest).
2. Extraia e mova `AnotAI.app` para `/Applications` ou `~/Applications`.
3. Se quiser usar o Whisper offline, instale o `whisper-cpp`:
   ```bash
   brew install whisper-cpp
   ```
4. A partir da `v1.7.3`, todas as próximas atualizações podem ser feitas em **1 clique** dentro do próprio app.

### Opção 2 — Compilar a partir do código-fonte

```bash
brew install whisper-cpp # opcional: necessário apenas para Whisper local ou fallback
git clone https://github.com/NatanMendes0/AnotAI-macos.git
cd AnotAI-macos
make install # compila em release e instala em ~/Applications/AnotAI.app
```

`make app` cria `build/AnotAI.app` para teste. `make install` valida e instala o app
em `~/Applications/AnotAI.app` e remove o bundle temporário de `build`, mantendo
uma única cópia instalada. A versão anterior é restaurada se a troca falhar.
Encerre o app antes de executar `make install`.

Outros alvos úteis do `Makefile`:
- `make run` — compila e abre `build/AnotAI.app`
- `make test` (`swift test`) — executa a suíte de testes (**97 testes em 22 suítes**)
- `make icon` — gera `Support/AppIcon.icns`
- `make clean` — limpa `.build` e `build`

### Assistente geral com histórico de conversas

Em **Assistente IA**, use **Nova conversa** (`⇧⌘N`) para iniciar outro assunto.
O histórico permite buscar títulos e mensagens, retomar conversas e manter um
rascunho em cada uma. O menu **⋯** de cada conversa oferece renomear e excluir.
Em janelas menores, o botão **Histórico de conversas** abre a lista.

As conversas são salvas em `assistant-conversations.json`, na raiz da biblioteca,
e acompanham a migração da pasta de gravações. Respostas em andamento permanecem
na conversa que as iniciou. É possível interromper uma resposta e tentar novamente
após uma falha, sem duplicar a pergunta no histórico.

---

## Arquitetura do Projeto

O projeto não utiliza dependências Swift externas — apenas frameworks nativos da Apple (`Package.swift`, macOS 14+, Swift 5.9+):

```text
Sources/AnotAI/
├── AnotAIApp.swift                 # App principal, atalhos (⌘N, ⌘., ⌘+, ⌘-, ⌘0) e MenuBarExtra
├── RecordingController.swift       # Controle de sessão de gravação e pipeline de áudio/STT
├── Audio/                          # MicRecorder, SystemAudioRecorder, StreamConverter, RecordingSession, WavWriter, AudioLevelHistory
├── Transcription/                  # TranscriptionPipeline, WhisperTranscriber, WhisperModels, CloudTranscriber, TranscriptionAudio
├── Enhance/                        # Enhancer (Groq/Gemini/OpenAI/Anthropic/Ollama) e Templates
├── Storage/                        # Meeting, MeetingStore, LibraryStorage, LibraryController
├── MCP/                            # MCPSpec, MCPService (15 tools), MCPHTTPServer, MCPStdioTransport, MCPServerManager
├── UI/                             # Views SwiftUI bento, RecordingOverlayController, CoastalTheme, UIScale
└── Support/                        # AppVersion, AppSettings, UpdateChecker, UpdateInstaller, AnotAICLI, KeyPool, KeychainHelper, Permissions
```

### Estrutura das reuniões em disco

```text
<Pasta da Biblioteca>/
├── categories.json                 # Categorias criadas pelo usuário
├── templates.json                  # Templates personalizados
├── meetings/
│   └── YYYY-MM-DD-HHmmss-<uuid8>/
│       ├── meeting.json            # Metadados, notas, transcrição, resumo e chat
│       ├── notes.md                # Notas rápidas
│       ├── transcript.md           # Transcrição formatada
│       ├── enhanced.md             # Resumo por IA
│       ├── mic.wav                 # Áudio do microfone (16 kHz mono)
│       └── system.wav              # Áudio do sistema (16 kHz mono)
└── Backups de migração/            # Cópias preservadas em conflitos de migração
```

---

## Servidor MCP & CLI Interno

### CLI disponível no binário

```bash
AnotAI --version                  # exibe a versão instalada
AnotAI --mcp                      # executa servidor MCP sobre stdio (JSON-RPC 2.0)
AnotAI --mcp-serve [--port 4041]  # executa servidor HTTP/SSE/REST MCP
AnotAI --mcp-test                 # executa testes do protocolo MCP
AnotAI --selftest                 # testa armazenamento, WAV e parser
AnotAI --transcribe arquivo.wav   # transcreve um WAV usando a config Whisper do app
AnotAI --enhance-test             # testa o provedor de IA configurado
AnotAI --mictest [log]            # diagnostica 3,5 s de microfone com e sem cancelamento de eco
```

> **Modo Live vs. Headless:** quando a janela do AnotAI está aberta, chamadas via `AnotAI --mcp` são encaminhadas automaticamente à instância ativa (permitindo iniciar/parar gravações e ler a transcrição ao vivo). Se o app estiver fechado, o servidor lê e escreve direto nos arquivos locais.

### Exemplo para clientes `stdio` (`claude_desktop_config.json`, Antigravity `mcp.json`, `.cursor/mcp.json`)

```json
{
  "mcpServers": {
    "anotai": {
      "command": "/Users/SEU_USUARIO/Applications/AnotAI.app/Contents/MacOS/AnotAI",
      "args": ["--mcp"]
    }
  }
}
```

### Ferramentas, Recursos e Prompts MCP

- **15 Ferramentas:** `list_meetings`, `get_meeting`, `search_meetings`, `create_meeting`, `update_notes`, `set_enhanced_notes`, `enhance_meeting`, `delete_meeting`, `list_categories`, `create_category`, `list_templates`, `get_recording_status`, `start_recording`, `stop_recording`, `get_live_transcript`.
- **3 Recursos:** `anotai://status`, `anotai://meetings`, `anotai://meetings/{id}`.
- **3 Prompts:** `summarize_meeting`, `extract_action_items`, `meeting_prep`.

---

## Solução de problemas

- **“SwiftPM indisponível” durante a compilação:** algumas instalações das Command Line Tools possuem versões divergentes entre SwiftPM e SDK; `Scripts/build-app.sh` recorre automaticamente ao `swiftc` direto.
- **Permissão de áudio do sistema ativa, mas captura falha:** reinicie o AnotAI após conceder a permissão em *Ajustes do Sistema → Privacidade e Segurança → Gravação de Tela e Áudio do Sistema*.
- **Alucinações do Whisper em trechos silenciosos:** o AnotAI aplica gate de silêncio e filtra artefatos conhecidos (como `[BLANK_AUDIO]` e `Thank you.`), mas ruído de fundo intenso ainda pode gerar falsos positivos.
- **Eco ou falha no microfone:** ative o cancelamento de eco em **Configurações → Gravação** (ou use fones de ouvido). Para diagnosticar o driver de microfone, execute `AnotAI --mictest`.

---

## Releases Automáticas (CI/CD)

Todo `push` na branch `main` dispara o workflow **Build macOS Release** (`.github/workflows/build-macos.yml`), que calcula a próxima versão de patch via `Scripts/prepare-release.py`, roda `swift test`, gera e verifica a assinatura de `AnotAI.app`, empacota `anotAI-vX.X.X.zip` e publica a release no GitHub — pronta para ser instalada em 1 clique pelos usuários.

---

## Licença

MIT — consulte [LICENSE](LICENSE). O AnotAI não é afiliado, endossado nem associado à Granola Inc. 🎙️
