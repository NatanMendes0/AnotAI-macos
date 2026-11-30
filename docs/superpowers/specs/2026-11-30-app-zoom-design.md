# Design: Zoom Global da Interface (⌘+ / ⌘- / ⌘0)

**Data:** 2026-11-30  
**Escopo:** App AnotAI para macOS (`Sources/AnotAI/`)  
**Status:** Rascunho para revisão

---

## 1. Intenção e Motivação

Permitir que qualquer pessoa — especialmente usuários com baixa visão ou desconforto ao ler textos pequenos — aumente ou diminua o tamanho da interface inteira do AnotAI usando os atalhos padrão do macOS (`⌘+`, `⌘-` e `⌘0`), o menu do aplicativo e um controle dedicado em **Configurações → Geral**. A escolha fica salva entre sessões para que todo o aplicativo mantenha sempre uma escala visual consistente e confortável.

---

## 2. Objetivos, Não-Objetivos e Anti-Objetivos

### Objetivos
- **Zoom global e uniforme:** Todos os textos e controles das janelas e painéis do AnotAI escalam juntos a partir de um único fator persistido (`uiScale`).
- **Atalhos padrão do Mac:**
  - `⌘+` (e `⌘=` sem exigir `Shift`) aumenta o zoom.
  - `⌘-` diminui o zoom.
  - `⌘0` restaura para o padrão (`100%`).
- **Descoberta pelo menu e por Configurações:**
  - Menu do macOS com ações explícitas de aumentar, diminuir e restaurar o zoom (além de exibir os atalhos).
  - Controle na aba **Geral** de **Configurações**, logo abaixo das opções existentes (abaixo de **Pasta de gravações**), permitindo alterar e restaurar o zoom sem usar atalhos de teclado.
- **Persistência entre sessões:** A preferência é salva em `AppSettings` (`UserDefaults`) e aplicada automaticamente ao abrir o app, inclusive em janelas secundárias e painéis flutuantes.
- **Layout resiliente:** Containers hoje fixos (barra lateral, configurações, cabeçalhos, cards, diálogos internos) adaptam dimensões, espaçamento ou rolagem para que nada seja cortado ou sobreposto em zoom elevado.

### Não-Objetivos
- Níveis de zoom independentes por painel, aba ou reunião (o comportamento desejado é um tamanho único para todo o app).
- Escalar menus nativos do sistema (`NSMenu` da barra de menu e do ícone na barra de status `MenuBarExtra`) ou painéis nativos do macOS (`NSOpenPanel`, `NSSavePanel`, `.alert`, `.confirmationDialog`), que seguem as preferências de acessibilidade do próprio sistema operacional.
- Alterar a paleta de cores (`CoastalTheme`) ou o visual padrão em `100%`.

### Anti-Objetivos
- Aplicar `.scaleEffect(...)` na raiz das janelas (borra bordas de `1 pt` e desalinharia cursor/seleção de texto do `NSTextView` em `NotesEditor`).
- Escalar apenas as notas/transcrição e deixar barra lateral, abas, cabeçalhos ou configurações em `10.5–13 pt`.
- Exigir reinicialização do app para aplicar a mudança de zoom.

---

## 3. Restrições Técnicas

- **Plataforma:** macOS 14+ (`Package.swift`), SwiftUI com janelas e painéis AppKit (`NSWindow` / `NSPanel`).
- **Persistência:** `AppSettings` usa `@AppStorage` apoiado em `AppSettingsDefaults.store`.
- **Acessibilidade e movimento:** Respeitar `CoastalTheme`, `WorkspaceMotion` e `@Environment(\.accessibilityReduceMotion)` já existentes.
- **Atalhos existentes:** Preservar `⌘N`, `⌘.`, `⌘,` e `⌘↩` sem conflitos.
- **Compatibilidade de teclado macOS:** Em teclados US e ABNT2, o sinal `+` exige `Shift + =`, enquanto muitos usuários pressionam `⌘=` esperando `⌘+`. O comando de aumentar zoom deve responder tanto a `⌘=` quanto a `⌘+` (inclusive teclas equivalentes do teclado numérico, se aplicável), evitando frustração.
- **Uso de `TextEditor` e `MarkdownView`:**
  - `NotesEditor` usa `TextEditor` (AppKit `NSTextView` por baixo), que obedece diretamente ao modificador `.font(...)` com tamanho em pontos.
  - `MarkdownView` usa `AttributedString(markdown:)` para negrito/itálico/código inline e blocos estruturados (`heading`, `bullet`, `numbered`, `quote`, `table`); o tamanho base e os tamanhos por bloco precisam escalar juntos sem perder os atributos inline.
- **Janelas múltiplas:** O app possui a janela principal (`id: "main"`), a janela de Configurações (`id: "settings"`), a sheet `SetupSheet` e dois painéis flutuantes em `RecordingOverlayController` (controles compactos e anotações rápidas). Todas precisam receber a escala atualizada em tempo real.

---

## 4. Abordagens Consideradas

1. **Abordagem 1 — Fator de escala próprio (`uiScale`) via `@Environment` + layout adaptativo *(Escolhida)***  
   Armazenar `uiScale: Double` em `AppSettings`, injetar em `@Environment(\.uiScale)` nas janelas/painéis e centralizar o cálculo de fontes em um helper tipográfico único usado por todas as views de `Sources/AnotAI/UI/`. Ajustar os containers com largura/altura fixas para acomodar a escala escolhida.
   - *Vantagens:* Incrementos previsíveis e idênticos em todo o app; funciona de forma consistente em `TextEditor`, `MarkdownView`, `Picker`, botões e listas; preserva nitidez nativa de fontes e bordas.
   - *Desvantagens:* Toca todos os arquivos de UI que declaram `.font(...)` e exige revisar larguras fixas.

2. **Abordagem 2 — `DynamicTypeSize` + `@ScaledMetric` *(Descartada)***  
   Mapear o zoom para presets de `DynamicTypeSize` do SwiftUI.
   - *Por que foi descartada:* No macOS, os degraus entre presets não são uniformes e componentes com base AppKit (`TextEditor`, `Picker`) não escalam de forma confiável apenas via `DynamicTypeSize`.

3. **Abordagem 3 — Escala geométrica na raiz com `.scaleEffect(...)` *(Descartada)***  
   Escalar a árvore de views como bitmap/transformação.
   - *Por que foi descartada:* Prejudica nitidez de linhas de `1 pt` e quebra precisão de clique/seleção de texto no `TextEditor`.

---

## 5. Arquitetura e Decisões de Design

### 5.1 Modelo de Escala e Persistência (`AppSettings`)
- Adicionar `@AppStorage("uiScale", store: AppSettingsDefaults.store) var uiScale: Double = 1.0` em `AppSettings`.
- Definir uma lista ordenada e discreta de degraus confortáveis (incluindo `1.0` exatamente), cobrindo redução leve até ampliação forte para baixa visão, por exemplo:  
  `[0.85, 0.90, 1.00, 1.10, 1.25, 1.40, 1.60, 1.80, 2.00]` (de `85%` a `200%`).
- Expor na API de `AppSettings`:
  - `clampedUIScale` (ou clamp automático ao ler/gravar para nunca sair de `0.85...2.00` caso haja valor inválido salvo).
  - `zoomIn()`, `zoomOut()`, `resetZoom()`.
  - `canZoomIn`, `canZoomOut`, `isDefaultZoom`.
  - Formatação percentual legível (ex.: `"100%"`, `"125%"`).
- Toda alteração em `uiScale` dispara `objectWillChange` (padrão do `@AppStorage` em `ObservableObject`), atualizando imediatamente todas as cenas e painéis que observam `settings`.

### 5.2 Sistema Tipográfico Escalado (`Sources/AnotAI/UI/`)
- Criar um `EnvironmentKey` `uiScale` (padrão `1.0`) e um helper de view/fonte (por exemplo, em `UIScale.swift` ou `CoastalTheme.swift`) com duas entradas claras:
  1. **Tamanho explícito:** `.anotaiFont(size:weight:design:)` (ou `Font.anotai(size:..., scale:...)`) multiplicando `size * uiScale`.
  2. **Estilos semânticos existentes:** um mapeamento explícito para os estilos usados hoje no app (`.largeTitle`, `.title2`, `.title3`, `.headline`, `.body`, `.callout`, `.caption`, `.caption2`) convertendo seus tamanhos base padrão do macOS e multiplicando por `uiScale`, de modo que nenhum `Text` ou controle fique congelado em tamanho fixo.
- Aplicar também em `AnotAIButtonStyle` (que é um `ButtonStyle` SwiftUI e pode ler `@Environment(\.uiScale)` diretamente) para que botões `.anotaiStandard` e `.anotaiPrimary` escalem fonte e padding proporcionalmente.
- Aplicar em `CoastalTheme.anotaiTab(isSelected:)` (atualmente fixo em `12.5 pt`), convertendo-o em `ViewModifier` com `@Environment(\.uiScale)` para que todas as abas (`Notas`, `Resumo por IA`, `Prompt...`, `Transcrição`, `Perguntar à IA`) acompanhem o zoom.
- Garantir cobertura completa em todos os arquivos de `Sources/AnotAI/UI/`:
  - `ContentView.swift` (banners, toast, `EmptyHomeState` e `SetupSheet`)
  - `SidebarView.swift` (título AnotAI, botões, busca, cabeçalhos de categoria, `SidebarRow`, rodapé)
  - `MeetingDetailView.swift` (título da reunião, metadados, badge do autor, pickers de Categoria/Template, botões, abas, `MeetingMinutesPromptPane`)
  - `NotesEditor.swift` (`TextEditor` e placeholder, incluindo modo compacto das notas flutuantes)
  - `EnhancedNotesView.swift` (estado vazio, loading e `MarkdownView` — headings, listas, citações, tabelas e parágrafos)
  - `TranscriptView.swift` (estado vazio, botão de retranscrição, tags de falante, timestamps e falas)
  - `AskView.swift` (campo de pergunta, estado vazio, sugestões rápidas, `ChatBubble` usuário e assistente)
  - `RecordBar.swift` (status de gravação, timer, status de transcrição, botões Pausar/Parar)
  - `AudioSourceMeter.swift` (rótulo "Microfone"/"Computador" na versão completa; manter o medidor compacto legível)
  - `SettingsView.swift` (sidebar de abas, títulos, cards, descrições, listas de chaves, MCP, modelos e atualizações)
  - `SetupSheet.swift` e `LibrarySetupView.swift` (boas-vindas, escolha de pasta, recuperação de biblioteca e permissões)
  - `RecordingOverlayController.swift` (`FloatingRecordingNotes` e `FloatingRecordingControls`)

### 5.3 Comandos de Menu e Atalhos de Teclado (`AnotAIApp.swift`)
- Adicionar comandos de zoom no bloco `.commands` da cena principal em `AnotAIApp.swift`, posicionados no menu padrão `View` via `CommandGroup(after: .toolbar)` (ou agrupados logicamente antes de opções de janela):
  - **Aumentar zoom**: `⌘=` como atalho visível principal no menu (ou `⌘+`), e suporte funcional a `⌘+` (Shift+`=`) e `⌘=` para garantir que funcione em teclados US e ABNT2 sem depender de `Shift`. Desabilitado quando `!settings.canZoomIn`.
  - **Diminuir zoom**: atalho `⌘-`. Desabilitado quando `!settings.canZoomOut`.
  - **Tamanho padrão (100%)** (ou **Tamanho real** / **Restaurar zoom** com exibição do percentual atual): atalho `⌘0`. Desabilitado quando `settings.isDefaultZoom`.
- Importante: garantir que a injeção de `.environment(\.uiScale, settings.uiScale)` esteja na raiz de `Window("main")`, `Window("settings")`, `SetupSheet` e nos `NSHostingView` de `RecordingOverlayController`.
- Verificar foco com `TextEditor`: no macOS, atalhos de menu com modificador `.command` (`⌘+`, `⌘-`, `⌘0`) são interceptados pelo menu principal da aplicação antes do `NSTextView`, funcionando mesmo com o cursor dentro das notas ou do campo de título/busca.
- Atenção ao painel flutuante `FloatingRecordingNotes`: por ser um `NSPanel` não-ativador (`nonactivatingPanel`), ele pode receber foco de teclado sem ativar o menu do app principal. Quando a janela principal ou de configurações estiver ativa, os comandos de menu funcionam normalmente; como a preferência vive em `AppSettings`, as notas flutuantes refletem o mesmo zoom imediatamente.

### 5.4 Controle em Configurações → Geral (`SettingsView.swift`)
- Na aba **Geral** (`GeneralSettingsTab`), dentro do `.anotaiCard()` principal, adicionar um `Divider()` logo abaixo da seção **Pasta de gravações** e inserir a nova seção **Tamanho do texto e zoom**:
  - Título em negrito/semibold escalado (`"Tamanho do texto e zoom"`) + legenda curta informando a finalidade e os atalhos (`"Aumenta ou reduz textos e controles em todo o app (⌘+, ⌘- e ⌘0)."`).
  - Linha de controles com:
    - Botão `-` (ou ícone `minus`) para diminuir (`settings.zoomOut()`), desabilitado em `!settings.canZoomOut`, com `accessibilityLabel("Diminuir zoom")`.
    - Indicador atual (ou `Picker` de seleção direta dos percentuais `85%`..`200%` para quem prefere escolher o nível direto em um clique) mostrando o valor atual (ex.: `100%`).
    - Botão `+` (ou ícone `plus`) para aumentar (`settings.zoomIn()`), desabilitado em `!settings.canZoomIn`, com `accessibilityLabel("Aumentar zoom")`.
    - Botão `"Restaurar padrão"` (ou `"100%"`), desabilitado quando `settings.isDefaultZoom`.

### 5.5 Adaptação de Containers e Layouts Fixos
Com zoom até `200%`, textos que hoje cabem confortavelmente podem quebrar ou truncar se os containers permanecerem rígidos:
- **Barra lateral (`SidebarView`):** A largura hoje é fixa em `226 pt` (`ContentView.swift`). Deve crescer suavemente com a escala (por exemplo, `min(max(226 * uiScale, 210), 360)`), e itens como o botão **Nova reunião**, busca e cabeçalhos de categoria devem permitir crescimento vertical sem cortar conteúdo.
- **Divisor de reunião (`MeetingSplitView`):** Hoje usa constantes `345` (mínimo das notas) e `273` (mínimo do inspector). Como a janela principal tem `minWidth: 960`, a fórmula de `limits` precisa continuar segura (`minimum` nunca excedendo `maximum`) para evitar crash ou layout inválido em qualquer escala, permitindo que o usuário ajuste a largura livremente.
- **Cabeçalho da reunião (`MeetingDetailView`):**
  - Os pickers de **Categoria** (`maxWidth: 145`) e **Template do Resumo** (`maxWidth: 190`) devem escalar suas larguras máximas com `uiScale` (ou usar `ViewThatFits` para quebrar em duas linhas quando a janela estiver estreita em zoom alto).
  - O badge `"Feito por Natan Mendes 🤖"` deve continuar legível sem esmagar o título; em larguras muito apertadas ou zoom extremo, `ViewThatFits` ou layout flexível evita sobreposição.
- **Janela de Configurações (`SettingsView`):**
  - Hoje tem `.frame(width: 760, height: 580)` e sidebar fixa em `186 pt`. Escalar a janela e a sidebar proporcionalmente (respeitando limites da tela via `NSScreen.main?.visibleFrame`, e tornando a lista de abas da esquerda rolável se necessário), mantendo a `.scrollView` já existente no conteúdo de cada aba.
- **Sheets e Onboarding (`SetupSheet`, `LibrarySetupView`):**
  - Larguras fixas (`width: 560` em `SetupSheet`, `width: 490` / `maxWidth: 520` em `LibrarySetupView`) devem escalar de forma limitada e contar com `ScrollView` quando a altura crescer em zoom alto, para que o botão **Concluir** / **Continuar** nunca fique fora da tela.
- **Barra de gravação e overlays (`RecordBar`, `AudioSourceMeter`, `RecordingOverlayController`):**
  - `RecordBar` já usa `ViewThatFits`; verificar botões `Pausar`/`Parar` e `AudioSourceMeter` completo para que não cortem.
  - `FloatingRecordingControls` (`232 × 44 pt`) contém apenas ícones e barras de onda (sem texto); pode manter seu tamanho compacto ou escalar apenas discretamente o ícone, enquanto `FloatingRecordingNotes` já é redimensionável pelo usuário e herda o zoom do `NotesEditor`.
- **Ícones de botões e espaçamentos:** Botões quadrados/compactos (ex.: `34×34` no `AskView`, `28×28` no `MeetingDetailView`, `22×22` no `SidebarView`) devem escalar `frame` ou usar padding relativo para manter área clicável confortável em zooms maiores.

---

## 6. Estratégia de Verificação

- **Testes unitários (`Tests/AnotAITests/`):**
  - Persistência de `uiScale` em `AppSettings` (valor padrão `1.0`, `zoomIn`, `zoomOut`, `resetZoom`, limites mínimo/máximo e clamping de valores inválidos em `UserDefaults`).
  - Mapeamento do helper tipográfico (cálculo de tamanho escalado por fator e estilos semânticos).
- **Build & CLI:** `swift test` e build completo do app macOS para garantir compilação limpa sem warnings.
- **Verificação visual / manual (ou via selftest/automação se aplicável):** Testar em `85%`, `100%`, `150%` e `200%` na janela principal, `TextEditor`, `MarkdownView` (com tabelas), `TranscriptView`, `AskView`, `SettingsView`, `SetupSheet` e menu bar (`⌘+`, `⌘=`, `⌘-`, `⌘0`), além de reiniciar o app para confirmar persistência.

---

## 7. Pontos em Aberto para Quem For Implementar

- Escolha exata dos degraus intermediários de escala entre `85%` e `200%` (desde que `100%` seja o padrão e os limites ofereçam redução leve e ampliação confortável).
- Nome exato do arquivo/helper tipográfico (`UIScale.swift` vs extensão em `CoastalTheme.swift`).
- Ajuste fino de larguras máximas/mínimas em `SidebarView`, `SettingsView` e `SetupSheet` após inspeção visual em `200%`.
- Decidir se os atalhos `⌘+` e `⌘=` usarão dois `Button`s no menu (deixando o secundário oculto ou usando monitor/atalho dedicado) para que apenas uma entrada limpa apareça no menu `View` enquanto ambos os atalhos funcionam.
