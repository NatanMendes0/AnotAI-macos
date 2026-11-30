# 🎙️ AnotAI para macOS

> [!TIP]
> **Configuração sugerida:** use o Whisper local para manter a transcrição no Mac ou configure uma chave de API para transcrever com Groq, OpenAI ou OpenRouter. Para aprimorar notas e conversar com uma reunião, o AnotAI também integra Google Gemini, OpenAI e compatíveis, Anthropic Claude e Ollama local. É possível configurar mais de uma chave nos provedores compatíveis; o app alterna entre elas quando necessário.

**Um bloco de notas de reuniões de código aberto.** Grave com o microfone e o áudio do sistema, escreva notas rápidas durante a conversa e mantenha os arquivos sob seu controle.

O AnotAI não precisa de um bot para entrar na chamada. A transcrição pode ser processada localmente com Whisper ou enviada, em trechos de áudio, a um provedor de STT na nuvem. Depois, você pode aprimorar as notas com um provedor de IA local ou remoto.

O AnotAI continua o desenvolvimento do [Muesli 1.5.1 para macOS](https://github.com/NatanMendes0/muesli-macos/commit/1334c1251373d3e86d86861f1d0eaf3c290f5f2f). Ambos os apps podem ser instalados lado a lado.

## Como funciona

```mermaid
flowchart LR
    A[🎙 Microfone\n“Eu”] -->|AVAudioEngine + cancelamento de eco| C[Divisão em trechos\n~20 s, com detecção de silêncio]
    B[🔊 Áudio do sistema\n“Outras pessoas” — Zoom, Meet etc.] -->|Captura de áudio do ScreenCaptureKit| C
    C -->|Trechos WAV mono, 16 kHz| D[Whisper local ou\nAPI de transcrição na nuvem]
    D --> E[Transcrição\ncom identificação das fontes]
    F[✍️ Notas rápidas] --> G[✨ Aprimorar]
    E --> G
    G -->|Provedor de IA escolhido| H[Resumo por IA\n+ decisões e ações]
    E --> I[💬 Perguntar\nà reunião]
```

- **Sem bot na chamada.** O áudio do sistema é capturado pelo macOS via ScreenCaptureKit. Assim, o AnotAI pode funcionar com Zoom, Meet, Teams, Slack e outras chamadas que reproduzam áudio no Mac.
- **Separação das fontes de áudio.** O microfone e o áudio do sistema são capturados em fluxos separados e identificados na transcrição.
- **Privacidade visível durante a gravação.** O aviso informa se a captura está configurada para microfone e áudio do sistema ou somente microfone, se a transcrição é local ou usa um serviço na nuvem, se há fallback local e se o Resumo por IA automático enviará texto para uma IA. O AnotAI captura áudio, **não grava nem salva vídeo da tela**.
- **Categorias de reuniões.** Crie quantas categorias quiser, mova reuniões entre elas, recolha ou expanda cada categoria e inicie gravações em uma categoria pelo menu **⋯** ao lado de **+ Nova reunião**.
- **Arquivos acessíveis.** Cada reunião é armazenada em uma pasta com `meeting.json`, `notes.md`, `transcript.md`, `enhanced.md` e, quando gravados, `mic.wav` e `system.wav`. Seus dados não ficam presos a um formato proprietário.

## Organização e transcrição

- **Organização flexível:** categorias podem ser criadas, renomeadas e excluídas. Excluir uma categoria não apaga as reuniões; elas passam para **Sem categoria**.
- **Barra lateral mais compacta:** cada categoria pode ser recolhida ou expandida individualmente. O estado fica salvo entre execuções do app; durante uma busca, as categorias com resultados se expandem para mostrar as reuniões encontradas.
- **Gravação rápida por categoria:** abra **⋯** ao lado de **+ Nova reunião** e escolha a categoria na seção **Gravar em categoria** para iniciar a gravação usando as opções de captura configuradas. Você também pode abrir o menu **⋯** da categoria e escolher **gravar aqui**.
- **Tela inicial:** clique no nome **AnotAI**, no topo da barra lateral, para conferir a captura, a transcrição e a pasta de destino. O botão **+ Nova reunião** centraliza a criação de reuniões.
- **Controle flutuante:** ao gravar, um pin arrastável aparece sobre as outras janelas, com ícones para pausar ou retomar, parar e abrir as anotações rápidas. O bloco pop-up compartilha as notas da reunião e salva automaticamente, inclusive ao fechar ou parar. Você pode ativar ou desativar o pin em **Configurações → Gravação**.
- **Visualizadores de áudio:** microfone e computador têm ondas de barras verticais em azul, alimentadas pelo áudio de cada fonte. Os visualizadores aparecem na barra da reunião e em versão compacta no pin; na pausa e no silêncio, as barras ficam baixas.
- **Categoria por reunião:** escolha ou altere a categoria nos detalhes da reunião ou pelo menu de contexto na barra lateral.
- **Aviso técnico de privacidade:** durante a gravação, o AnotAI informa o destino do áudio e do texto conforme as configurações ativas. Desativar o lembrete personalizado não oculta esse aviso.
- **Transcrição local ou na nuvem:** escolha Whisper local ou os serviços de STT compatíveis. Com a transcrição na nuvem, trechos de áudio são enviados ao provedor selecionado; o Whisper local pode servir como fallback, se estiver instalado e configurado.

## Releases para macOS

Cada push na branch `main` roda os testes, compila o AnotAI e publica um arquivo `anotAI-vX.X.X.zip`. A primeira release usa a versão do projeto. As seguintes incrementam a versão de correção automaticamente, ou usam uma versão mais alta definida no código e no `Info.plist`.

A descrição usa a seção correspondente do `CHANGELOG.md` quando ela existe. Para as outras versões, o workflow lista os commits desde a release anterior.

## Início rápido

```bash
brew install whisper-cpp # somente para usar o Whisper local ou fallback local
git clone https://github.com/NatanMendes0/AnotAI-macos.git
cd AnotAI-macos
make run
```

Na primeira abertura, o AnotAI apresenta a gravação, a transcrição e o Resumo por IA, e pede que você confirme onde salvar as reuniões. O destino inicial é `iCloud Drive/AnotAI/meetings` quando o iCloud Drive estiver acessível. Caso contrário, o app oferece `~/Library/Application Support/AnotAI/Library/meetings`. Ao escolher outra pasta, o destino é a subpasta `AnotAI/meetings` dentro dela.

Se já usava o Muesli, você pode copiar o histórico na primeira abertura. Se escolher salvar as reuniões no iCloud Drive, o macOS sincroniza os arquivos com a sua conta. O AnotAI tem permissões, ajustes e chaves próprios.

Em **Configurações → Geral**, você pode trocar a pasta ou restaurar o padrão. O AnotAI copia o histórico antes de ativar o novo destino. Se a mesma reunião tiver versões diferentes, ele usa a versão da biblioteca ativa e guarda a outra em **Backups de migração**, na pasta da biblioteca de destino. Se o Finder mostrar itens do iCloud que ainda estejam apenas na nuvem, selecione **Baixar Agora** nesses itens antes de tentar copiar novamente.

Depois da apresentação, o app pode abrir o checklist de configuração:

1. **Microfone** — conceda a permissão solicitada pelo macOS.
2. **Áudio do sistema** — habilite o AnotAI em *Ajustes do Sistema → Privacidade e Segurança → Gravação de Áudio e Sistema*. O macOS exige essa permissão mesmo para capturar somente áudio. Reinicie o AnotAI depois de concedê-la.
3. **Provedor de IA** *(opcional)* — configure Groq, Gemini, OpenAI ou compatível, Anthropic ou Ollama. Provedores remotos recebem texto da reunião quando você usa **Aprimorar** ou **Perguntar**; o Ollama pode processar essas solicitações localmente.

Você pode gravar e anotar assim que liberar o microfone. Para transcrever, escolha um provedor na nuvem ou configure o executável e um modelo do Whisper local em **Configurações → Transcrição**.

Durante a gravação, o aviso técnico mostra o comportamento configurado para captura, transcrição, fallback e aprimoramento automático. Não é criado arquivo de vídeo.

Fluxo básico: clique em **+ Nova reunião**, converse e anote os pontos importantes, clique em **Parar gravação** e use **✨ Aprimorar** para gerar o **Resumo por IA** — ou deixe o aprimoramento automático ativado nas configurações.

## Dicas de uso

- **Gere um Resumo por IA.** Abra a aba **Prompt para Resumo por IA** e selecione **Copiar prompt e transcrição** para colar as instruções, anotações e a transcrição disponível na IA de sua preferência.
- **Faça notas rápidas, sem se preocupar com a forma.** Anotações como `rever preço — Ana cuida do redesign` já ajudam: a transcrição fornece o contexto e suas notas destacam o que importa.
- **Escolha o Template do Resumo.** Os templates Executivo, 1:1, Standup, Alinhamento Semanal, Comercial e Entrevista mudam a estrutura do Resumo por IA. Selecione um deles no cabeçalho da reunião.
- **Prefira fones de ouvido.** O cancelamento de eco ajuda a evitar que o áudio dos outros participantes volte pelo microfone. Fones melhoram ainda mais a separação das fontes.
- **Transcreva novamente a partir do áudio.** No menu **⋯**, você pode reprocessar os arquivos de áudio com Whisper local — por exemplo, depois de trocar o modelo ou se a transcrição não tiver sido concluída.
- **Pergunte sobre uma reunião.** Selecione **Perguntar à IA** ao lado de **Transcrição** no painel direito. As respostas usam as notas e a transcrição da reunião. Arraste o divisor ao lado das notas para ajustar a largura do painel.
- **Organize a barra lateral.** Recolha categorias que não estiver usando para ter uma visão geral mais compacta; expanda-as novamente quando quiser acessar as conversas.

## Provedores de IA para aprimorar notas e responder perguntas

| Provedor | Configuração | Observações |
|---|---|---|
| **Automático** | Configure um ou mais provedores | Tenta os provedores configurados nesta ordem: Groq, Gemini, Anthropic, OpenAI e Ollama. |
| **Groq** | Chave de API em Configurações → Modelos de IA | API de chat compatível com OpenAI; permite rotação entre várias chaves. |
| **Google Gemini** | Chave de API em Configurações → Modelos de IA | API `generateContent` do Gemini; permite rotação entre várias chaves. |
| **OpenAI e compatíveis** | Chave de API e URL-base em Configurações → Modelos de IA | Aceita endpoints compatíveis com OpenAI, inclusive endpoints locais ou proxies. |
| **Anthropic Claude** | Chave de API em Configurações → Modelos de IA | Usa a API Messages da Anthropic; permite rotação entre várias chaves. |
| **Ollama** | Execute o Ollama e selecione um modelo | Endpoint local de chat. Transcrições longas são reduzidas para caber no limite do prompt. |

Para **transcrição de fala (STT)**, os mecanismos disponíveis são Whisper local, Groq, OpenAI e OpenRouter. O STT na nuvem envia trechos de áudio ao provedor selecionado. O Whisper local pode ser usado como fallback quando configurado.

## Modelos Whisper

| Modelo | Tamanho aproximado | Indicação |
|---|---:|---|
| `tiny.en` | 75 MB | Máquinas mais antigas |
| **`base.en`** | 142 MB | Opção recomendada para começar |
| `small.en` | 466 MB | Áudio ruidoso ou sotaques variados |
| `large-v3-turbo` | 1,5 GB | Maior qualidade e outros idiomas; configure o idioma como `auto` |

Baixe e selecione modelos em **Configurações → Transcrição**.

## Arquitetura

```text
Sources/AnotAI/
├── Audio/                      captura e divisão do áudio
│   ├── MicRecorder             captura via AVAudioEngine e processamento de voz opcional (AEC)
│   ├── SystemAudioRecorder     captura de áudio via ScreenCaptureKit; quadros de vídeo são descartados
│   ├── StreamConverter         conversão para áudio mono Int16 a 16 kHz
│   ├── RecordingSession        WAVs da sessão e trechos de ~20 s com detecção de silêncio
│   └── WavWriter               gravação progressiva de WAV
├── Transcription/
│   ├── WhisperTranscriber      integração com whisper-cli, JSON e filtros de artefatos
│   ├── TranscriptionPipeline   fila serial de trechos, segmentos e persistência
│   ├── CloudTranscriber        APIs de fala Groq/OpenAI/OpenRouter e divisão em lotes
│   └── WhisperModels           catálogo e download de modelos
├── Enhance/
│   ├── Enhancer                clientes Groq/Gemini/OpenAI/Anthropic/Ollama e prompts
│   └── Templates               estruturas de notas (Auto, 1:1, Vendas etc.)
├── Storage/MeetingStore        JSON como fonte de dados e espelhos Markdown; exclusão via Lixo
├── MCP/                        servidor Model Context Protocol (stdio, HTTP/SSE, REST e OpenAPI)
│   ├── MCPSpec                 especificação JSON-RPC 2.0 e AnyCodable
│   ├── MCPService              15 ferramentas, recursos e prompts MCP integrados ao app
│   ├── MCPHTTPServer           servidor HTTP/SSE nativo com Network.framework
│   ├── MCPStdioTransport       transporte stdio para CLI e IDEs locais
│   └── MCPServerManager        gerenciamento do ciclo de vida no app
├── UI/                         interface SwiftUI: barra lateral, abas, gravação, configuração
└── Support/                    preferências, Keychain, permissões e CLI interno
```

As categorias são armazenadas em `categories.json`; cada reunião guarda o identificador da categoria em `meeting.json`. Reuniões antigas sem esse campo continuam válidas e aparecem em **Sem categoria**.

O projeto não tem dependências Swift externas: usa frameworks da Apple e, opcionalmente, o executável `whisper-cli` para transcrição local.

### CLI interno e MCP

```bash
AnotAI --mcp                  # executa o servidor MCP sobre stdio (JSON-RPC 2.0)
AnotAI --mcp-serve            # executa o servidor HTTP/SSE MCP na porta padrão (4041)
AnotAI --selftest             # verifica armazenamento, WAV e parser
AnotAI --transcribe arquivo.wav # transcreve um arquivo pelo caminho Whisper do app
AnotAI --enhance-test         # testa o provedor de IA configurado
```

## Servidor MCP (Model Context Protocol)

O AnotAI inclui suporte nativo a **Model Context Protocol (MCP)**, permitindo que agentes e LLMs locais ou na nuvem consultem suas reuniões, notas, transcrições e controlem gravações ao vivo.

O servidor funciona em dois modos simultâneos:
1. **Local (`stdio`)**: ideal para **Claude Desktop**, **Antigravity**, **Cursor**, **Gemini CLI** e **Codex CLI**.
2. **HTTP / SSE / REST / OpenAPI**: ideal para conectar **Gemini Cloud**, **ChatGPT (Web / Custom GPTs / Actions)** e agentes remotos através de um túnel seguro.

### 1. Conectando Clientes Locais (stdio)

Adicione a configuração no arquivo correspondente do seu cliente de IA (substitua pelo caminho do seu executável ou utilize o bundle instalado em `/Applications/AnotAI.app` ou `~/Applications/AnotAI.app`):

#### Claude Desktop (`claude_desktop_config.json`) / Antigravity (`mcp.json`):
```json
{
  "mcpServers": {
    "anotai": {
      "command": "/Applications/AnotAI.app/Contents/MacOS/AnotAI",
      "args": ["--mcp"]
    }
  }
}
```

#### Cursor (`.cursor/mcp.json`):
```json
{
  "mcpServers": {
    "anotai": {
      "command": "/Applications/AnotAI.app/Contents/MacOS/AnotAI",
      "args": ["--mcp"]
    }
  }
}
```

> **Dica:** quando o aplicativo do AnotAI estiver aberto na sua barra de menus ou tela, as requisições enviadas via `AnotAI --mcp` são encaminhadas automaticamente para a janela ativa. Isso significa que ferramentas como `start_recording` e `stop_recording` controlam a gravação ao vivo na interface! Se o app estiver fechado, o servidor opera em modo headless diretamente contra os arquivos locais em disco.

---

### 2. Conectando Gemini Cloud e ChatGPT (Web / Custom GPTs)

Modelos hospedados na nuvem (como o ChatGPT Web ou o Gemini Cloud) não conseguem acessar diretamente o IP local `127.0.0.1` do seu Mac. Para conectá-los com segurança:

1. Ative o servidor em **Configurações → Servidor MCP** no AnotAI.
2. Copie seu **Token de Autenticação (Bearer)** gerado nas configurações.
3. Exponha a porta do AnotAI (padrão: `4041`) através de um túnel seguro, como o [Cloudflare Tunnel](https://developers.cloudflare.com/cloudflare-one/connections/connect-networks/) ou [ngrok](https://ngrok.com/):

```bash
# Com Cloudflare Tunnel:
cloudflared tunnel --url http://localhost:4041

# Ou com ngrok:
ngrok http 4041
```

#### Para o Gemini Cloud (MCP SSE):
Configure o conector MCP remoto apontando para o endpoint SSE do seu túnel:
- **URL SSE**: `https://<seu-tunnel>.trycloudflare.com/sse`
- **Cabeçalho de Autenticação**: `Authorization: Bearer <seu-token-mcp>`

#### Para o ChatGPT (Custom GPTs / Actions com OpenAPI):
O AnotAI gera automaticamente uma especificação OpenAPI 3.0 completa para todas as ferramentas:
- No editor do seu Custom GPT, clique em **Create new action**.
- Escolha **Import from URL** e informe: `https://<seu-tunnel>.trycloudflare.com/openapi.json`
- Em **Authentication**, selecione **API Key**, tipo **Bearer**, e cole seu token do AnotAI.
- Agora o ChatGPT pode pesquisar reuniões, buscar transcrições e adicionar anotações diretamente na sua conversa!

---

### Ferramentas disponíveis (Tools)

| Ferramenta | Descrição |
|---|---|
| `list_meetings` | Lista reuniões ordenadas por data (suporta limite, offset e filtro por categoria). |
| `get_meeting` | Obtém detalhes completos de uma reunião (metadados, notas, transcrição, resumo aprimorado). |
| `search_meetings` | Busca textual em títulos, notas, transcrições e resumos das reuniões. |
| `get_meeting_transcript` | Retorna a transcrição completa com marcações de tempo e identificação de oradores (Eu / Outros). |
| `get_meeting_notes` | Retorna as notas rápidas anotadas pelo usuário durante a reunião. |
| `get_meeting_enhanced` | Retorna o Resumo por IA (decisões, tópicos, próximos passos). |
| `update_meeting_notes` | Atualiza ou acrescenta novas anotações rápidas a uma reunião existente. |
| `update_meeting_enhanced` | Salva uma nova versão ou edição do Resumo por IA. |
| `list_categories` | Lista todas as categorias de reuniões configuradas. |
| `create_category` | Cria uma nova categoria no AnotAI com cor e ícone. |
| `set_meeting_category` | Associa uma reunião a uma categoria específica. |
| `list_templates` | Lista os modelos de notas disponíveis (1:1, Vendas, Stand-up, etc.). |
| `start_recording` | Inicia uma nova reunião e começa a gravação de áudio ao vivo. |
| `stop_recording` | Encerra a gravação da reunião em andamento. |
| `get_recording_status` | Verifica se há uma gravação ativa no momento, duração e contagem de trechos. |
| `get_live_transcript` | Retorna a transcrição em tempo real da reunião que está sendo gravada. |

### Recursos e Prompts MCP

- **Recursos (`resources/list`)**:
  - `anotai://status`: Status operacional do app e servidor.
  - `anotai://meetings`: Catálogo resumido de reuniões.
  - `anotai://meetings/{id}`: Dados completos de uma reunião em formato JSON/Markdown.
- **Prompts (`prompts/list`)**:
  - `summarize_meeting`: Prompt otimizado para gerar resumo executivo.
  - `extract_action_items`: Prompt para extrair decisões e tarefas com responsáveis.
  - `meeting_prep`: Prompt de preparação com base em reuniões anteriores da mesma categoria.

## Solução de problemas

- **“SwiftPM indisponível” durante a compilação** — algumas instalações das Command Line Tools incluem versões incompatíveis de SwiftPM e do SDK. `Scripts/build-app.sh` tenta compilar com `swiftc` diretamente como alternativa.
- **A permissão de áudio do sistema está ativa, mas a captura falha** — reinicie o AnotAI depois de conceder a permissão. Após recompilar o app, talvez seja necessário desativar e reativar a permissão, pois a assinatura local pode mudar.
- **A transcrição inclui palavras que ninguém disse durante o silêncio** — o Whisper pode alucinar em trechos silenciosos. O AnotAI detecta silêncio e filtra artefatos conhecidos, como “Thank you.” e `[BLANK_AUDIO]`, mas ambientes ruidosos ainda podem gerar falsos positivos.
- **O texto do microfone aparece também como áudio do sistema** — isso pode ocorrer usando alto-falantes com o cancelamento de eco desativado. Ative-o em **Configurações → Gravação** ou use fones de ouvido.
- **O microfone não grava ou há avisos de cancelamento de eco** — a unidade de processamento de voz da Apple (AUVoiceIO) pode falhar em alguns Macs, demorar para iniciar ou produzir silêncio. O AnotAI testa o mecanismo com limite de tempo, recorre ao microfone sem processamento quando necessário, verifica o áudio inicial e pode reiniciar a captura se o dispositivo de entrada mudar durante a reunião. Para diagnosticar, execute:
  `./build/AnotAI.app/Contents/MacOS/AnotAI --mictest` (mostra contagens de buffers e níveis de pico com o cancelamento de eco ligado e desligado).

## Próximos passos

- Integração com Calendário (EventKit): identificar reuniões e iniciar ou nomear gravações automaticamente
- Importação de reuniões do Granola
- Busca e conversa entre várias reuniões
- Aprimoramento em streaming, com o Resumo por IA sendo atualizado enquanto é gerado
- Assinatura e notarização oficiais para as versões distribuídas
- Suporte a Windows/Linux… talvez em uma contribuição da comunidade 🙂

## Licença

MIT — consulte [LICENSE](LICENSE). O AnotAI não é afiliado, endossado nem associado à Granola Inc.; “Granola” é citado apenas para descrever uma categoria de produto. 🎙️
