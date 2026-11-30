# Atualização Automática com 1 Clique no App Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Permitir que o usuário clique em um único botão **"Atualizar"** (no banner ou em **Configurações → Atualizações**) para o AnotAI baixar, validar, substituir o `.app` instalado (com backup/rollback) e reiniciar automaticamente na nova versão.

**Architecture:** Um módulo puro e testável (`UpdateInstaller.swift`) resolve o destino da instalação, extrai o `.zip` via `/usr/bin/ditto`, valida o bundle (`Info.plist`, executável e `codesign`), e gera/executa um script shell desacoplado que aguarda o encerramento do processo atual, faz a troca atômica com backup/rollback, remove `com.apple.quarantine` e reabre o novo app. `UpdateChecker` gerencia o estado (`UpdatePhase`) e aciona o fluxo a partir de `UpdateCornerBanner` e `UpdatesSettingsTab`.

**Tech Stack:** Swift 5.9, Foundation, AppKit, SwiftUI (macOS 14+), `/usr/bin/ditto`, `/usr/bin/codesign`, `/usr/bin/xattr`, `/usr/bin/osascript`, Swift Testing (`Testing`).

**Spec:** [docs/superpowers/specs/2026-11-30-in-app-auto-update-design.md](file:///Users/natan/Developer/AnotAI-macos/docs/superpowers/specs/2026-11-30-in-app-auto-update-design.md)

## Global Constraints

- Plataforma alvo: macOS 14+ (`Package.swift` — `.macOS(.v14)`).
- Zero dependências externas no `Package.swift`; compatível com compilação direta via `swiftc` em `Scripts/build-app.sh`.
- Sem alterações no workflow de release `.github/workflows/build-macos.yml`.
- Nunca encerrar/reiniciar durante gravação ativa (`recorder.isRecording || recorder.isChangingCapture`).
- Nunca apagar o `.app` atual antes de extrair e validar o novo `.app`; manter backup durante a troca para rollback automático se a cópia falhar.
- Mensagens de UI em Português (Brasil) e tipografia usando `.anotaiFont` / `.anotaiTextStyle` conforme `UIScale.swift`.

## Review Focus

- Clicar em atualizar com gravação em andamento (`isRecording == true`): deve bloquear antes de iniciar download ou encerramento, exibindo mensagem clara.
- `.zip` corrompido, sem `AnotAI.app` ou com `CFBundleIdentifier` diferente de `com.natanmendes.anotai`: deve falhar na validação, limpar staging e preservar o app atual.
- Caminhos com espaços ou apóstrofos (ex.: `/Users/O'Connor/Applications/AnotAI.app`): escaping POSIX no script não pode quebrar nem permitir injeção.
- Falha na cópia durante a substituição: o script auxiliar deve restaurar o backup temporário do app anterior.
- Cancelamento do diálogo de senha de administrador ao atualizar `/Applications/AnotAI.app` protegido: o app deve permanecer aberto e voltar ao estado `.idle` sem perder notas.

---

### Task 1: `UpdateInstaller` — Destino, Extração, Validação e Script de Troca com Rollback

**Files:**
- Create: `Sources/AnotAI/Support/UpdateInstaller.swift`
- Create: `Tests/AnotAITests/UpdateInstallerTests.swift`

**Interfaces:**
- Produces in `Sources/AnotAI/Support/UpdateInstaller.swift`:
  - `enum UpdateInstallTarget: Equatable { case replaceBundle(url: URL, requiresAdmin: Bool); case unsupported(reason: String) }`
  - `enum UpdateInstallerError: LocalizedError, Equatable`
  - `enum UpdateInstaller` with:
    - `static func resolveTarget(bundleURL: URL, isWritableDirectory: (URL) -> Bool, homeDirectory: URL) -> UpdateInstallTarget`
    - `static func extractZip(_ zipURL: URL, to destinationDir: URL) throws`
    - `static func findAppBundle(in extractedDir: URL) throws -> URL`
    - `static func validateAppBundle(_ appURL: URL, expectedBundleID: String = AppVersion.bundleID, verifyCodeSignature: Bool = true) throws`
    - `static func stripQuarantine(at appURL: URL)`
    - `static func shellQuote(_ value: String) -> String`
    - `static func buildInstallScript(pid: Int32, sourceApp: URL, targetApp: URL, stagingRoot: URL, userName: String?, relaunch: Bool) -> String`
    - `static func runDetachedInstallScript(scriptURL: URL, requiresAdmin: Bool, userName: String?) throws`

- [ ] **Step 1: Write failing tests in `Tests/AnotAITests/UpdateInstallerTests.swift`**

Write unit tests covering:
1. `resolveTargetHandlesStandardTranslocatedReadOnlyAndCLI`:
   - `~/Applications/AnotAI.app` (writable) -> `.replaceBundle(url: ~/Applications/AnotAI.app, requiresAdmin: false)`
   - `/Applications/AnotAI.app` (writable) -> `.replaceBundle(url: /Applications/AnotAI.app, requiresAdmin: false)`
   - `/Applications/AnotAI.app` (non-writable) -> `.replaceBundle(url: /Applications/AnotAI.app, requiresAdmin: true)`
   - `/private/var/folders/.../AppTranslocation/.../AnotAI.app` -> `.replaceBundle(url: ~/Applications/AnotAI.app, requiresAdmin: false)`
   - `/Volumes/AnotAI/AnotAI.app` -> `.replaceBundle(url: ~/Applications/AnotAI.app, requiresAdmin: false)`
   - `/tmp/.build/debug/AnotAI` (no `.app` extension) -> `.unsupported(...)`
2. `validateAppBundleAcceptsValidAndRejectsInvalidBundles`:
   - Creates temp `.app` bundles with `Contents/Info.plist` + `Contents/MacOS/AnotAI` (`0o755`):
     - valid (`com.natanmendes.anotai`, `verifyCodeSignature: false`) passes
     - mismatched `CFBundleIdentifier` throws
     - missing executable throws
3. `shellQuoteEscapesSpacesAndSingleQuotes`:
   - `UpdateInstaller.shellQuote("/Users/O'Connor/My Apps/AnotAI.app")` == `"'/Users/O'\\''Connor/My Apps/AnotAI.app'"`
4. `installScriptReplacesDummyAppAndCleansUpAfterProcessExit` and `installScriptRollsBackOnFailure`:
   - Spawns `/bin/sleep 0.2` (captures PID), builds `Dummy v1` and `Dummy v2` `.app` bundles in a temp directory containing a space (`"Test Apps"`), writes `buildInstallScript(..., relaunch: false)`, runs `/bin/sh` and verifies `targetApp` contains v2 marker file, v1 marker file is gone, and no `.backup` or `stagingRoot` remains.
   - Runs script with non-existent `sourceApp` against `targetApp` containing v1 marker file, verifies non-zero exit code AND `targetApp` still has v1 marker intact (rollback verified!).

- [ ] **Step 2: Run test to verify it fails**

Run: `swift test --filter UpdateInstallerTests`
Expected: FAIL because `UpdateInstaller` is not defined yet.

- [ ] **Step 3: Implement `Sources/AnotAI/Support/UpdateInstaller.swift`**

Implement `UpdateInstallTarget`, `UpdateInstallerError`, and `UpdateInstaller`:
- `resolveTarget`: handles `.app` check, `/AppTranslocation/` and `/Volumes/` redirection to `homeDirectory/Applications/AnotAI.app`, and `isWritableDirectory(parentDir)` check.
- `extractZip`: invokes `/usr/bin/ditto -xk <zip> <dest>` and throws `UpdateInstallerError` on non-zero exit.
- `findAppBundle`: inspects `extractedDir` root and 1-level subdirectories for `AnotAI.app` (or any `.app` whose `CFBundleIdentifier == AppVersion.bundleID`).
- `validateAppBundle`: parses `Contents/Info.plist`, checks `CFBundleIdentifier`, locates `CFBundleExecutable` (fallback `"AnotAI"`), checks `FileManager.default.isExecutableFile`, and when `verifyCodeSignature == true` runs `/usr/bin/codesign --verify --deep <appURL>` (throwing if non-zero).
- `stripQuarantine`: best-effort `/usr/bin/xattr -dr com.apple.quarantine <appURL>`.
- `buildInstallScript`:
  - Waits for `pid` to exit (up to 150 iterations × `0.1s` sleep).
  - Creates parent directory of `targetApp`.
  - If `targetApp` exists, moves it to `backupDir` (`"\(targetApp.path).backup.\(pid)"`); if `sourceApp` does not exist or `/usr/bin/ditto` fails, restores `backupDir` back to `targetApp` and exits `1`.
  - Removes `backupDir`, cleans `stagingRoot`, clears quarantine on `targetApp`, runs `lsregister -f` best-effort, and if `relaunch == true`, launches `/usr/bin/open -n <targetApp>` (if running as root via admin elevation and `userName` is set, uses `/usr/bin/su -l <userName> -c "open -n <targetApp>"`).
- `runDetachedInstallScript`:
  - If `requiresAdmin == false`: starts `/bin/sh <script>` detached (`standardOutput`/`standardError` to `FileHandle.nullDevice`, `standardInput = nil`) without `waitUntilExit()`.
  - If `requiresAdmin == true`: invokes `/usr/bin/osascript -e 'do shell script "..." with administrator privileges'` launching `/bin/sh <script> >/dev/null 2>&1 &`; if user cancels (stderr contains `-128` or `"User canceled"`), throws `UpdateInstallerError.cancelled`.

- [ ] **Step 4: Run tests to verify they pass**

Run: `swift test --filter UpdateInstallerTests`
Expected: PASS (all tests in `UpdateInstallerTests`).

- [ ] **Step 5: Commit**

```bash
git add Sources/AnotAI/Support/UpdateInstaller.swift Tests/AnotAITests/UpdateInstallerTests.swift
git commit -m "feat: add UpdateInstaller for safe bundle validation and atomic replacement"
```

---

### Task 2: `UpdateChecker` — Orquestração em 1 Clique, Estados e Guarda de Gravação

**Files:**
- Modify: `Sources/AnotAI/Support/UpdateChecker.swift`
- Modify: `Tests/AnotAITests/UpdateInstallerTests.swift`

**Interfaces:**
- Consumes: `UpdateInstaller.resolveTarget`, `extractZip`, `findAppBundle`, `validateAppBundle`, `stripQuarantine`, `buildInstallScript`, `runDetachedInstallScript`, `UpdateInstallTarget`, `UpdateInstallerError`.
- Produces in `Sources/AnotAI/Support/UpdateChecker.swift`:
  - `enum UpdatePhase: Equatable { case idle, downloading(progress: Double), preparing, installing }`
  - On `UpdateChecker`:
    - `@Published var installPhase: UpdatePhase = .idle`
    - `var isBusy: Bool` (`checking || installPhase != .idle`)
    - `func installUpdate(isRecording: Bool, currentBundleURL: URL = Bundle.main.bundleURL, terminateApp: @escaping () -> Void = { NSApp.terminate(nil) })`
  - Also sets `req.cachePolicy = .reloadIgnoringLocalCacheData` on `apiURL` and `webURL` in `fetchLatestRelease()`.

- [ ] **Step 1: Write failing tests for `UpdateChecker` update guards in `Tests/AnotAITests/UpdateInstallerTests.swift`**

Add tests on `@MainActor`:
1. `installUpdateBlocksWhileRecording`: sets `availableUpdate`, calls `checker.installUpdate(isRecording: true)`, asserts `checker.installPhase == .idle` and `checker.errorMessage != nil` (contains `"gravação"`).
2. `installUpdateRejectsNonAppBundle`: sets `availableUpdate`, calls `checker.installUpdate(isRecording: false, currentBundleURL: URL(fileURLWithPath: "/tmp/AnotAI"))`, asserts `checker.installPhase == .idle` and `checker.errorMessage != nil`.

- [ ] **Step 2: Run test to verify it fails**

Run: `swift test --filter UpdateInstallerTests`
Expected: FAIL because `UpdatePhase` and `installUpdate` are not defined yet.

- [ ] **Step 3: Update `Sources/AnotAI/Support/UpdateChecker.swift`**

- Add `UpdatePhase`, `@Published var installPhase: UpdatePhase = .idle`, `var isBusy: Bool`, and `installUpdate(isRecording:currentBundleURL:terminateApp:)`.
- Keep existing `downloadUpdate()` behavior working if needed or unify download delegate using an internal mode flag (`.downloadOnlyToDownloads` vs `.installFromStaging(targetURL:requiresAdmin:stagingRoot:terminateApp:)`), ensuring that during one-click install:
  - `.zip` is downloaded into `stagingRoot` (`temporaryDirectory/anotai-update-<uuid>`).
  - `installPhase` updates `.downloading(progress:)` smoothly, then `.preparing` while running `extractZip`, `findAppBundle`, `validateAppBundle`, `stripQuarantine` on a background `Task.detached(priority: .userInitiated)`.
  - On success, switches to `.installing`, flushes notes (`NotificationCenter.default.post(name: .flushMeetingNotes, object: nil)` and `RecordingController.shared?.store.flushNotes()`), builds and runs `install-update.sh` via `UpdateInstaller.runDetachedInstallScript(...)` (off main thread if `requiresAdmin == true` so UI stays responsive during the macOS auth dialog!), and only calls `terminateApp()` if launching the script succeeded.
  - On `UpdateInstallerError.cancelled` (admin dialog cancelled) or any error: cleans up `stagingRoot`, resets `installPhase = .idle`, `downloading = false`, and sets `errorMessage` appropriately (silent reset or non-alarming message on user cancel).
- Update `fetchLatestRelease()` requests to set `cachePolicy = .reloadIgnoringLocalCacheData`.

- [ ] **Step 4: Run tests**

Run: `swift test --filter UpdateInstallerTests`
Expected: PASS.

- [ ] **Step 5: Commit**

```bash
git add Sources/AnotAI/Support/UpdateChecker.swift Tests/AnotAITests/UpdateInstallerTests.swift
git commit -m "feat: add one-click installUpdate flow and phase tracking in UpdateChecker"
```

---

### Task 3: UI de 1 Clique em `UpdateCornerBanner` (`ContentView.swift`) e `UpdatesSettingsTab` (`SettingsView.swift`)

**Files:**
- Modify: `Sources/AnotAI/UI/ContentView.swift:33-45,165-210`
- Modify: `Sources/AnotAI/UI/SettingsView.swift:1353-1442`

**Interfaces:**
- Consumes: `UpdateChecker.installPhase`, `isBusy`, `errorMessage`, `installUpdate(isRecording:)`, `openReleasePage()`, `RecordingController.isRecording`, `RecordingController.isChangingCapture`.

- [ ] **Step 1: Update `UpdateCornerBanner` in `Sources/AnotAI/UI/ContentView.swift`**

- Pass `installPhase: updateChecker.installPhase`, `errorMessage: updateChecker.errorMessage`, `isRecording: recorder.isRecording || recorder.isChangingCapture`, `onInstall: { updateChecker.installUpdate(isRecording: recorder.isRecording || recorder.isChangingCapture) }`, `onOpenUpdates: ...`, `onDismiss: ...` into `UpdateCornerBanner`.
- When `installPhase == .idle`:
  - Show `"Nova versão: \(info.latestVersion)"` and `"Instalada: v\(info.currentVersion)"` (clickable or with a subtle `"Notas"` link button opening Configurações → Atualizações).
  - Primary **"Atualizar"** button triggers `onInstall()` directly (one-click!). If `isRecording`, show disabled state or let `onInstall` set the clear warning/error; also display `errorMessage` inline in a compact line if present.
- During `.downloading(let p)` / `.preparing` / `.installing`:
  - Show compact progress (`ProgressView`) + status label (`"Baixando \(Int(p * 100))%…"`, `"Preparando…"`, `"Instalando…"`) and hide `"✕"` dismiss button while installing.

- [ ] **Step 2: Update `UpdatesSettingsTab` in `Sources/AnotAI/UI/SettingsView.swift`**

- Add `@EnvironmentObject private var recorder: RecordingController` to `UpdatesSettingsTab`.
- Replace `"⬇️ Baixar Nova Versão (.zip)"` with **"Atualizar e reiniciar"** calling `updateChecker.installUpdate(isRecording: recorder.isRecording || recorder.isChangingCapture)`.
- Show live status for `.downloading(let progress)` (determinate `ProgressView(value: progress)` + percentage), `.preparing` (indeterminate `ProgressView` + `"Extraindo e validando atualização…"`), and `.installing` (`"Substituindo app e reiniciando…"`).
- Disable **"Atualizar e reiniciar"** and **"Verificar atualizações"** while `updateChecker.isBusy`, and show clear warning caption when `recorder.isRecording || recorder.isChangingCapture`.
- Keep `"🌐 Ver no GitHub"` available when `installPhase == .idle`.

- [ ] **Step 3: Run tests and verify build**

Run: `swift test`
Expected: PASS (all suites).

- [ ] **Step 4: Commit**

```bash
git add Sources/AnotAI/UI/ContentView.swift Sources/AnotAI/UI/SettingsView.swift
git commit -m "feat: wire one-click update UI in corner banner and Settings"
```

---

### Task 4: Verificação Final e Build Release (`make app`)

**Files:**
- Verify: `Sources/AnotAI/`
- Verify: `Tests/AnotAITests/`

- [ ] **Step 1: Static check for raw `.font(` regressions in edited UI files**

Run: `grep -rn "\.font(" Sources/AnotAI/UI/{ContentView,SettingsView}.swift || echo "clean"`
Expected: `clean`.

- [ ] **Step 2: Run full test suite**

Run: `swift test`
Expected: All test suites pass with 0 failures.

- [ ] **Step 3: Build and verify signed release app bundle**

Run: `make app && /usr/bin/codesign --verify --strict build/AnotAI.app`
Expected: `Built build/AnotAI.app` and strict codesign verification exits `0`.
