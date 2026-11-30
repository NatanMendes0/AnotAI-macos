# Design: Atualização Automática com 1 Clique no App

**Data:** 2026-11-30  
**Escopo:** `Sources/AnotAI/Support/`, `Sources/AnotAI/UI/ContentView.swift`, `Sources/AnotAI/UI/SettingsView.swift`  
**Status:** Rascunho para revisão

---

## 1. Intenção e Motivação

Hoje o [UpdateChecker.swift](file:///Users/natan/Developer/AnotAI-macos/Sources/AnotAI/Support/UpdateChecker.swift) detecta novas releases no GitHub e baixa o `.zip` para `~/Downloads`, mas exige que o usuário abra o Finder, extraia o arquivo, apague o `AnotAI.app` antigo e mova o novo manualmente. Esta funcionalidade transforma a atualização em um fluxo **de 1 clique dentro do próprio AnotAI**: ao clicar em **"Atualizar"** (tanto no banner superior quanto em **Configurações → Atualizações**), o app baixa, valida, substitui a versão instalada e reinicia automaticamente na nova versão.

---

## 2. Objetivos, Não-Objetivos e Anti-Objetivos

### Objetivos
- **Atualização com 1 clique:** Clicar em **"Atualizar"** no `UpdateCornerBanner` (`ContentView.swift`) ou em **"Atualizar e reiniciar"** em **Configurações → Atualizações** (`SettingsView.swift`) executa o download, extração, validação, substituição e reinício automaticamente.
- **Proteção de gravação ativa:** Se houver gravação em andamento (`recorder.isRecording` ou `recorder.isChangingCapture`), impedir o reinício imediato e mostrar mensagem clara orientando a finalizar a gravação primeiro.
- **Substituição segura e com rollback:** Extrair em diretório temporário, validar o novo `AnotAI.app` antes de tocar no bundle atual, guardar backup temporário durante a troca para restaurar em caso de falha, limpar atributo `com.apple.quarantine` e relançar o app atualizado.
- **Suporte aos locais comuns de execução no macOS:**
  - `~/Applications/AnotAI.app` ou `/Applications/AnotAI.app` gravável: substitui diretamente.
  - `/Applications/AnotAI.app` sem permissão de escrita do usuário atual: solicita autorização nativa de administrador do macOS *antes* de encerrar o app; se cancelada, mantém o app em execução sem alterações.
  - App em execução via *App Translocation* (`/AppTranslocation/`) ou volume somente leitura (`/Volumes/`): instala em `~/Applications/AnotAI.app`.
  - Execução fora de um `.app` (ex.: `swift run` em desenvolvimento): informa claramente em vez de tentar sobrescrever o binário.
- **Sem poluir `~/Downloads`:** O download e a extração ocorrem em pasta temporária de staging, limpa ao finalizar.
- **Transparência e escape:** Exibir progresso no banner e na aba Atualizações, mantendo o botão **"Ver no GitHub"** na aba Atualizações e acesso aos detalhes da versão.

### Não-Objetivos
- Adicionar dependências externas (como Sparkle) no `Package.swift` — o projeto preserva zero dependências externas e compatibilidade com o fallback `swiftc` de `Scripts/build-app.sh`.
- Alterar o pipeline de release no GitHub Actions (`.github/workflows/build-macos.yml`).
- Atualização silenciosa em segundo plano sem ação do usuário.

### Anti-Objetivos
- Encerrar ou reiniciar o app no meio de uma gravação ativa.
- Apagar o `AnotAI.app` instalado antes de baixar, extrair e validar o novo bundle.
- Deixar o usuário sem app instalado caso a cópia/movimentação falhe (obrigatório manter backup até a cópia concluir).

---

## 3. Restrições Técnicas

- **Plataforma:** macOS 14+, Swift 5.9, AppKit + SwiftUI, zero pacotes externos.
- **Persistência de notas antes do reinício:** Antes de encerrar para troca do bundle, chamar `NotificationCenter.default.post(name: .flushMeetingNotes, object: nil)` e `RecordingController.shared?.store.flushNotes()`.
- **Cache da API do GitHub:** Usar `cachePolicy = .reloadIgnoringLocalCacheData` ao consultar `releases/latest` para não exibir versões defasadas em cache local.
- **Relançamento:** Um `.app` no macOS não deve ser sobrescrito enquanto seu próprio processo ainda mantém arquivos mapeados; um script shell auxiliar desacoplado espera o PID atual terminar (`kill -0`), realiza a troca atômica com backup/rollback e reabre o novo `.app` com `open -n`.
- **Assinatura em CI:** Releases atuais do GitHub Actions são assinadas ad-hoc (`codesign --sign -`); o validador verifica a estrutura do `.app`, `CFBundleIdentifier == AppVersion.bundleID` (`com.natanmendes.anotai`), presença de executável em `Contents/MacOS/AnotAI` e, se disponível, integridade de assinatura com `/usr/bin/codesign --verify --deep --strict` (ou `--verify`).

---

## 4. Abordagens Consideradas

1. **Abordagem 1 — Auto-atualizador nativo em Swift + helper desacoplado *(Escolhida)***  
   Estender `UpdateChecker` com um módulo `UpdateInstaller` em Swift puro usando `URLSession`, `/usr/bin/ditto`, validação de bundle e um script shell temporário desacoplado com backup/rollback.
   - *Vantagens:* Zero dependências externas, funciona com o pipeline atual do GitHub Releases, fluxo de 1 clique no banner e em Configurações.
   - *Desvantagens:* Requer cuidados explícitos com escaping de caminhos, backup/rollback, quarentena e elevação opcional para `/Applications`.

2. **Abordagem 2 — Framework Sparkle + `appcast.xml` *(Descartada)***  
   - *Por que foi descartada:* Introduz dependência binária externa no `Package.swift`, quebra o build direto com `swiftc` em `Scripts/build-app.sh` e exige gerenciar chaves EdDSA e `appcast.xml` no CI.

---

## 5. Arquitetura e Fluxo Detalhado

### 5.1 Resolução de Destino e Validação (`Sources/AnotAI/Support/UpdateInstaller.swift`)
Criar `UpdateInstaller` com tipos e helpers puros e testáveis:
- `enum UpdateInstallTarget: Equatable`:
  - `.replaceBundle(url: URL, requiresAdmin: Bool)` — substitui `Bundle.main.bundleURL` (ou instala em `~/Applications/AnotAI.app` quando translocado/somente leitura).
  - `.unsupported(reason: String)` — quando `Bundle.main.bundleURL.pathExtension != "app"` (ex.: execução via `swift run`).
- `static func resolveTarget(bundleURL: URL, isWritableDirectory: (URL) -> Bool, homeDirectory: URL) -> UpdateInstallTarget`:
  - Se `bundleURL.pathExtension.lowercased() != "app"` -> `.unsupported(...)`.
  - Se caminho contém `"/AppTranslocation/"` ou começa com `"/Volumes/"` -> `.replaceBundle(url: homeDirectory.appendingPathComponent("Applications/AnotAI.app"), requiresAdmin: false)`.
  - Se `isWritableDirectory(bundleURL.deletingLastPathComponent())` -> `.replaceBundle(url: bundleURL, requiresAdmin: false)`.
  - Caso contrário -> `.replaceBundle(url: bundleURL, requiresAdmin: true)`.
- `static func findAppBundle(in extractedDir: URL) throws -> URL`:
  - Procura `AnotAI.app` na raiz ou em até 1 subnível de `extractedDir`.
- `static func validateAppBundle(_ appURL: URL, expectedBundleID: String = AppVersion.bundleID) throws`:
  - Lê `Contents/Info.plist` e valida `CFBundleIdentifier == expectedBundleID`.
  - Verifica que `Contents/MacOS/AnotAI` (ou `CFBundleExecutable`) existe e é executável (`isExecutableFile`).
  - Executa `/usr/bin/codesign --verify` no `.app` extraído para garantir que o pacote não veio corrompido.
- `static func shellQuote(_ value: String) -> String` e `static func buildInstallScript(pid: Int32, sourceApp: URL, targetApp: URL, userName: String?, relaunch: Bool) -> String`:
  - Gera script POSIX `sh` seguro que:
    1. Aguarda até ~15s o processo `pid` encerrar (`kill -0`).
    2. Cria diretório pai do destino se não existir (`mkdir -p`).
    3. Se `targetApp` já existe, move para `targetApp.backup.<pid>` temporário.
    4. Copia/move `sourceApp` para `targetApp` (`ditto` preservando permissões e symlinks). Se falhar, restaura `targetApp.backup.<pid>` e sai com erro.
    5. Remove `targetApp.backup.<pid>`, limpa staging e remove `com.apple.quarantine` (`xattr -dr com.apple.quarantine "$TARGET" || true`).
    6. Registra no LaunchServices (`lsregister -f "$TARGET"` best-effort) e, se `relaunch == true`, abre o novo app (`open -n "$TARGET"`, usando `launchctl asuser` / `sudo -u` se rodou elevado como root para reabrir na sessão do usuário).

### 5.2 Fluxo de Atualização no `UpdateChecker` (`Sources/AnotAI/Support/UpdateChecker.swift`)
- Novo estado publicado em `UpdateChecker`:
  ```swift
  enum UpdatePhase: Equatable {
      case idle
      case downloading(progress: Double)
      case preparing
      case installing
  }
  ```
  Mantendo `@Published var installPhase: UpdatePhase = .idle` (além de compatibilidade com `downloading` / `downloadProgress` / `errorMessage`).
- Método principal: `func installUpdate(isRecording: Bool)`:
  1. Se `isRecording`: define `errorMessage = "Pare a gravação antes de instalar a atualização."` e retorna sem baixar/reiniciar.
  2. Se já estiver em `.downloading`, `.preparing` ou `.installing`, ignora cliques duplicados.
  3. Resolve o destino com `UpdateInstaller.resolveTarget(...)`; se `.unsupported(let reason)`, define `errorMessage = reason` (e mantém `"Ver no GitHub"` acessível).
  4. Inicia download do `.zip` para diretório temporário único em `FileManager.default.temporaryDirectory`.
  5. Ao finalizar download:
     - Passa para `.preparing`: extrai com `/usr/bin/ditto -xk`, localiza e valida `AnotAI.app`.
     - Passa para `.installing`: faz flush das notas (`NotificationCenter.default.post(name: .flushMeetingNotes, object: nil)` e `RecordingController.shared?.store.flushNotes()`).
     - Grava `install-update.sh` em staging e dispara:
       - Se `requiresAdmin == false`: inicia `/bin/sh <script>` desacoplado (`Process`) e encerra com `NSApp.terminate(nil)`.
       - Se `requiresAdmin == true`: solicita execução elevada via `NSAppleScript("do shell script ... with administrator privileges")`. Se o usuário cancelar (erro `-128`), limpa staging, volta para `.idle` e mantém o app aberto; se autorizar, o script inicia desacoplado em background (`>/dev/null 2>&1 &`) e o app chama `NSApp.terminate(nil)`.
  6. Qualquer erro antes da entrega ao script limpa a pasta de staging, volta `installPhase = .idle` e exibe `errorMessage`.

### 5.3 Interface no Banner e em Configurações (`ContentView.swift` e `SettingsView.swift`)
- **`UpdateCornerBanner` (`ContentView.swift`):**
  - Quando `installPhase == .idle`: mostra título `"Nova versão: \(info.latestVersion)"`, `"Instalada: v\(info.currentVersion)"`, botão primário **"Atualizar"** (disparando `updateChecker.installUpdate(isRecording: recorder.isRecording || recorder.isChangingCapture)`), botão secundário discreto ou clique no texto para abrir **Configurações → Atualizações** (para ver release notes), e `"✕"` para dispensar.
  - Durante `.downloading(let p)`, `.preparing`, `.installing`: mostra indicador de progresso compacto e rótulo claro (`"Baixando \(Int(p * 100))%…"`, `"Preparando…"`, `"Instalando…"`) com botão desabilitado; esconde o `"✕"` durante a instalação crítica.
  - Se `updateChecker.errorMessage != nil` (ex.: usuário clicou durante gravação), exibe o aviso diretamente ou abre o banner/toast com a mensagem clara.
- **`UpdatesSettingsTab` (`SettingsView.swift`):**
  - Recebe `@EnvironmentObject private var recorder: RecordingController` (já injetado na cena `settings`).
  - Substitui o botão `"⬇️ Baixar Nova Versão (.zip)"` pelo botão primário **"Atualizar e reiniciar"** (desabilitado se `updateChecker.isBusy` ou `recorder.isRecording || recorder.isChangingCapture`), mantendo `"🌐 Ver no GitHub"` ao lado.
  - Exibe barra de progresso durante download e spinner + texto de status durante extração/validação/instalação, além de aviso claro se houver gravação ativa impedindo o reinício.

---

## 6. Estratégia de Verificação

- **Testes unitários (`Tests/AnotAITests/UpdateInstallerTests.swift`):**
  - `resolveTarget`: valida caminhos em `~/Applications`, `/Applications` somente leitura (`requiresAdmin: true`), `/AppTranslocation/...`, `/Volumes/...` e executável fora de `.app`.
  - `validateAppBundle`: cria bundle `.app` mínimo temporário válido e casos inválidos (`bundleID` divergente, executável ausente) verificando aprovação e rejeição correta.
  - `buildInstallScript` e execução real ponta a ponta em diretório temporário: cria `DummyApp v1` e `DummyApp v2` em `/tmp`, gera e roda `install-update.sh` com `relaunch: false` após encerrar um subprocesso dummy (`sleep`), confirmando que `DummyApp.app` foi substituído por `v2` e os arquivos temporários de backup/staging foram limpos — além de testar rollback quando a fonte é inválida/falha.
  - `UpdateChecker.installUpdate(isRecording: true)`: confirma que bloqueia e preenche `errorMessage` sem iniciar download.
- **Build & Testes completos:** `swift test` e `make app` passando sem regressões.

---

## 7. Pontos em Aberto para Quem For Implementar

- Formato exato de apresentação de erro no `UpdateCornerBanner` caso o download/instalação falhe a partir do banner (exibir inline no banner ou redirecionar para `UpdatesSettingsTab` / toast do `recorder`).
- Detalhes exatos da invocação assíncrona de `NSAppleScript` / `osascript` desacoplada para `requiresAdmin == true` sem travar a UI.
