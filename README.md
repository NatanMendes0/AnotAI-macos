# anotAI para macOS

**Grave, transcreva e organize suas reuniões no Mac.** O anotAI é um aplicativo de código aberto que captura seu microfone e o áudio da chamada sem adicionar um bot. Você pode escrever notas durante a conversa, transcrever com Whisper local ou na nuvem e usar IA para resumir e consultar suas reuniões.

[Baixar para macOS](https://github.com/NatanMendes0/AnotAI-macos/releases/latest) · [Ver mudanças](CHANGELOG.md)

![Janela do anotAI com a biblioteca de reuniões, o resumo e a transcrição](docs/screenshots/macos-reuniao.jpg)

*As capturas deste README usam reuniões e conversas fictícias em uma biblioteca de demonstração.*

## Instalação

O app requer **macOS 14 ou posterior**.

1. Baixe `anotAI-vX.X.X.zip` na [página da versão mais recente](https://github.com/NatanMendes0/AnotAI-macos/releases/latest).
2. Extraia o ZIP, mova o app para **Aplicativos** e abra-o.
3. Na primeira abertura, escolha a pasta da biblioteca. Para gravar, conceda acesso ao **Microfone** e, se quiser capturar o som da chamada, a **Gravação de Tela e Áudio do Sistema** nos ajustes de privacidade do macOS. O app usa essa segunda permissão apenas para capturar áudio.

Para transcrever offline, instale o `whisper-cli` e baixe um modelo em **Configurações → Transcrição**. Com o Homebrew instalado, use:

```bash
brew install whisper-cpp
```

Em **Configurações → Atualizações**, consulte novas versões e instale-as pelo próprio app.

## Da gravação ao resumo

1. Na tela **Antes de gravar**, confira quais fontes de áudio serão capturadas, o mecanismo de transcrição e a pasta de destino.
2. Clique em **Nova reunião**. Escreva na aba **Notas** ou abra as notas rápidas pelo controle flutuante. O mesmo controle permite pausar, retomar e parar.
3. No painel **Transcrição**, **Eu** identifica o áudio do microfone e **Outros** identifica o áudio do sistema. Os horários ajudam a localizar os trechos.
4. Depois da reunião, selecione um modelo de notas e clique em **Aprimorar com IA** para transformar suas notas e a transcrição em um resumo. Use **Exportar** para levar o conteúdo em Markdown.

## Converse com suas reuniões

Use **Perguntar à IA** dentro de uma reunião para consultar suas notas e sua transcrição. Você pode pedir decisões, próximos passos ou um rascunho de e-mail de acompanhamento.

![Aba Perguntar à IA respondendo sobre os próximos passos da reunião](docs/screenshots/macos-perguntar-ia.jpg)

Abra **Assistente IA** na barra lateral para consultar a biblioteca. O assistente pode buscar reuniões e cruzar informações entre elas. Cada conversa tem seu próprio histórico e rascunho. Use **Nova conversa** (`⇧⌘N`) para começar outro assunto.

![Assistente IA com o histórico de conversas e uma pergunta sobre a biblioteca de exemplo](docs/screenshots/macos-assistente-ia.jpg)

## Configurações e dados

- **Transcrição.** Escolha Whisper local ou Groq Whisper, OpenAI e OpenRouter. Para usar a nuvem com reserva offline, instale um modelo local e ative a opção de reserva.
- **Modelos de IA.** Configure Groq, Gemini, Anthropic, OpenAI e compatíveis ou Ollama. As chaves ficam no Keychain do macOS. Use Ollama para processar os pedidos de IA no próprio Mac.
- **Modelos de Notas.** Use os modelos incluídos ou crie seus próprios modelos de resumo.
- **Gravação.** Ative a captura de áudio do sistema, ajuste o cancelamento de eco e escolha se o controle flutuante aparece durante a reunião.
- **Geral.** Altere o tema, o zoom (`⌘+`, `⌘-`, `⌘0`), o aprimoramento automático e a pasta da biblioteca. É possível copiar o histórico existente ao trocar de pasta.

![Configurações de transcrição com a opção Whisper Local](docs/screenshots/macos-transcricao.jpg)

A biblioteca fica na pasta escolhida na primeira abertura. Cada reunião ocupa uma subpasta de `meetings/` com metadados em `meeting.json`, notas e transcrição em Markdown e as faixas WAV quando há gravação. O histórico do Assistente IA fica em `assistant-conversations.json` na raiz da biblioteca.

Quando você seleciona um serviço de transcrição na nuvem, o app envia trechos de áudio ao provedor. Quando você usa um modelo de IA remoto para resumir ou conversar, o app envia as notas e trechos de texto usados como contexto.

## Integração via MCP

O servidor MCP permite acessar reuniões, notas, categorias e controles de gravação por clientes compatíveis. Para usar `stdio`, configure o caminho absoluto do binário e o argumento `--mcp`. Se você instalou em `~/Applications`, o caminho começa em `/Users/SEU_USUARIO/Applications`.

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

Com o app aberto, o CLI encaminha pedidos à instância ativa, inclusive operações de gravação e consulta da transcrição ao vivo. Com o app fechado, o servidor acessa os arquivos da biblioteca.

Em **Configurações → Servidor MCP**, você também pode habilitar HTTP/SSE na porta padrão `4041`, consultar o token Bearer e copiar a configuração. O servidor expõe `/openapi.json` e uma API REST.

![Aba Servidor MCP com o status do servidor local, a porta HTTP/SSE, as opções de autenticação e o guia stdio](docs/screenshots/macos-servidor-mcp.jpg)

## Desenvolvimento

O app usa SwiftUI, AVAudioEngine e ScreenCaptureKit, com Swift 5.9 ou posterior e SDK do macOS 14 ou posterior.

```bash
git clone https://github.com/NatanMendes0/AnotAI-macos.git
cd AnotAI-macos
make run
make test
```

`make app` gera `build/AnotAI.app`. Para instalar em `~/Applications`, encerre o app e rode `make install`.

<details>
<summary>Comandos de diagnóstico</summary>

No diretório que contém o binário `AnotAI`:

```bash
./AnotAI --version
./AnotAI --selftest
./AnotAI --mcp-test
./AnotAI --mcp-serve --port 4041
./AnotAI --transcribe reuniao.wav
./AnotAI --enhance-test
./AnotAI --mictest
```

Se o áudio do sistema continuar indisponível depois de conceder a permissão, encerre e reabra o app. Se o microfone captar o som das caixas, use fones ou teste o cancelamento de eco em **Configurações → Gravação**.

</details>

## Origem e licença

O anotAI dá continuidade ao Muesli 1.5.1 para macOS com uma identidade de aplicativo própria. Você pode manter os dois apps instalados e importar o histórico do Muesli na configuração inicial. [Código de origem](https://github.com/NatanMendes0/muesli-macos/commit/1334c1251373d3e86d86861f1d0eaf3c290f5f2f) · [Licença MIT](LICENSE)
