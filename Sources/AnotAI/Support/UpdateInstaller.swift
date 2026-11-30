import Foundation

enum UpdateInstallTarget: Equatable {
    case replaceBundle(url: URL, requiresAdmin: Bool)
    case unsupported(reason: String)
}

enum UpdateInstallerError: LocalizedError, Equatable {
    case extractionFailed(String)
    case appBundleNotFound
    case invalidBundle(String)
    case cancelled
    case launchFailed(String)

    var errorDescription: String? {
        switch self {
        case .extractionFailed(let detail):
            return "Falha ao extrair a atualização: \(detail)"
        case .appBundleNotFound:
            return "O arquivo baixado não contém um pacote AnotAI.app válido."
        case .invalidBundle(let detail):
            return "O pacote de atualização é inválido: \(detail)"
        case .cancelled:
            return "Atualização cancelada."
        case .launchFailed(let detail):
            return "Não foi possível iniciar o instalador da atualização: \(detail)"
        }
    }
}

enum UpdateInstaller {
    static func resolveTarget(
        bundleURL: URL = Bundle.main.bundleURL,
        isWritableDirectory: (URL) -> Bool = { FileManager.default.isWritableFile(atPath: $0.path) },
        homeDirectory: URL = FileManager.default.homeDirectoryForCurrentUser
    ) -> UpdateInstallTarget {
        guard bundleURL.pathExtension.lowercased() == "app" else {
            return .unsupported(
                reason: "A atualização automática funciona apenas no aplicativo empacotado (.app). Use “Ver no GitHub” para baixar."
            )
        }

        let path = bundleURL.path
        if path.contains("/AppTranslocation/") || path.hasPrefix("/Volumes/") {
            let userAppsTarget = homeDirectory
                .appendingPathComponent("Applications", isDirectory: true)
                .appendingPathComponent("AnotAI.app", isDirectory: false)
            return .replaceBundle(url: userAppsTarget, requiresAdmin: false)
        }

        let normalizedBundleURL = URL(fileURLWithPath: bundleURL.path, isDirectory: false)
        let parent = normalizedBundleURL.deletingLastPathComponent()
        return .replaceBundle(url: normalizedBundleURL, requiresAdmin: !isWritableDirectory(parent))
    }

    static func extractZip(_ zipURL: URL, to destinationDir: URL) throws {
        try FileManager.default.createDirectory(at: destinationDir, withIntermediateDirectories: true)
        let result = try runProcess(
            executable: "/usr/bin/ditto",
            arguments: ["-xk", zipURL.path, destinationDir.path]
        )
        guard result.status == 0 else {
            throw UpdateInstallerError.extractionFailed(
                result.stderr.isEmpty ? "ditto retornou erro \(result.status)" : result.stderr
            )
        }
    }

    static func findAppBundle(in extractedDir: URL) throws -> URL {
        let fm = FileManager.default
        let direct = extractedDir.appendingPathComponent("AnotAI.app", isDirectory: true)
        if fm.fileExists(atPath: direct.path) {
            return direct
        }

        let topItems = (try? fm.contentsOfDirectory(
            at: extractedDir,
            includingPropertiesForKeys: [.isDirectoryKey],
            options: [.skipsHiddenFiles]
        )) ?? []

        var candidates: [URL] = []
        for item in topItems {
            if item.pathExtension.lowercased() == "app" {
                candidates.append(item)
            } else if (try? item.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) == true {
                let nested = (try? fm.contentsOfDirectory(
                    at: item,
                    includingPropertiesForKeys: nil,
                    options: [.skipsHiddenFiles]
                )) ?? []
                candidates.append(contentsOf: nested.filter { $0.pathExtension.lowercased() == "app" })
            }
        }

        if let matchingID = candidates.first(where: { bundleIdentifier(of: $0) == AppVersion.bundleID }) {
            return matchingID
        }
        if let first = candidates.first {
            return first
        }
        throw UpdateInstallerError.appBundleNotFound
    }

    static func validateAppBundle(
        _ appURL: URL,
        expectedBundleID: String = AppVersion.bundleID,
        verifyCodeSignature: Bool = true
    ) throws {
        let plistURL = appURL.appendingPathComponent("Contents/Info.plist")
        guard let data = try? Data(contentsOf: plistURL),
              let plist = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any],
              let bundleID = plist["CFBundleIdentifier"] as? String else {
            throw UpdateInstallerError.invalidBundle("Info.plist ausente ou ilegível.")
        }

        guard bundleID == expectedBundleID else {
            throw UpdateInstallerError.invalidBundle("Identificador inesperado (\(bundleID)).")
        }

        let executableName = (plist["CFBundleExecutable"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines)
        let resolvedName = (executableName?.isEmpty == false) ? executableName! : "AnotAI"
        let executableURL = appURL
            .appendingPathComponent("Contents/MacOS", isDirectory: true)
            .appendingPathComponent(resolvedName)
        guard FileManager.default.isExecutableFile(atPath: executableURL.path) else {
            throw UpdateInstallerError.invalidBundle("Executável principal ausente.")
        }

        if verifyCodeSignature {
            let verify = try runProcess(
                executable: "/usr/bin/codesign",
                arguments: ["--verify", "--deep", appURL.path]
            )
            guard verify.status == 0 else {
                throw UpdateInstallerError.invalidBundle(
                    verify.stderr.isEmpty ? "Falha na verificação de assinatura." : verify.stderr
                )
            }
        }
    }

    static func stripQuarantine(at appURL: URL) {
        _ = try? runProcess(
            executable: "/usr/bin/xattr",
            arguments: ["-dr", "com.apple.quarantine", appURL.path]
        )
    }

    static func shellQuote(_ value: String) -> String {
        "'" + value.replacingOccurrences(of: "'", with: "'\\''") + "'"
    }

    static func buildInstallScript(
        pid: Int32,
        sourceApp: URL,
        targetApp: URL,
        stagingRoot: URL,
        userName: String?,
        relaunch: Bool
    ) -> String {
        let src = shellQuote(sourceApp.path)
        let dst = shellQuote(targetApp.path)
        let parent = shellQuote(targetApp.deletingLastPathComponent().path)
        let backup = shellQuote("\(targetApp.path).backup.\(pid)")
        let staging = shellQuote(stagingRoot.path)
        let lsregister = "/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister"

        var relaunchBlock = ""
        if relaunch {
            if let userName, !userName.isEmpty {
                let user = shellQuote(userName)
                relaunchBlock = """
                if [ "$(/usr/bin/id -u)" = "0" ]; then
                    TARGET_UID="$(/usr/bin/id -u \(user) 2>/dev/null || true)"
                    if [ -n "$TARGET_UID" ]; then
                        /bin/launchctl asuser "$TARGET_UID" /usr/bin/sudo -u \(user) -H /usr/bin/open -n \(dst) >/dev/null 2>&1 || true
                    fi
                else
                    /usr/bin/open -n \(dst) >/dev/null 2>&1 || true
                fi
                """
            } else {
                relaunchBlock = "/usr/bin/open -n \(dst) >/dev/null 2>&1 || true"
            }
        }

        return """
        #!/bin/sh
        set -eu

        PID=\(pid)
        SRC=\(src)
        DST=\(dst)
        PARENT=\(parent)
        BACKUP=\(backup)
        STAGING=\(staging)

        ATTEMPTS=0
        while /bin/kill -0 "$PID" 2>/dev/null; do
            ATTEMPTS=$((ATTEMPTS + 1))
            if [ "$ATTEMPTS" -ge 150 ]; then
                exit 1
            fi
            /bin/sleep 0.1
        done

        /bin/mkdir -p "$PARENT"

        HAD_BACKUP=0
        if [ -e "$DST" ]; then
            /bin/rm -rf "$BACKUP"
            /bin/mv "$DST" "$BACKUP"
            HAD_BACKUP=1
        fi

        restore_backup() {
            /bin/rm -rf "$DST" 2>/dev/null || true
            if [ "$HAD_BACKUP" -eq 1 ] && [ -e "$BACKUP" ]; then
                /bin/mv "$BACKUP" "$DST" 2>/dev/null || true
            fi
        }

        if [ ! -d "$SRC" ]; then
            restore_backup
            exit 1
        fi

        if ! /usr/bin/ditto "$SRC" "$DST"; then
            restore_backup
            exit 1
        fi

        /bin/rm -rf "$BACKUP" 2>/dev/null || true
        /bin/rm -rf "$STAGING" 2>/dev/null || true
        /usr/bin/xattr -dr com.apple.quarantine "$DST" 2>/dev/null || true
        \(shellQuote(lsregister)) -f "$DST" >/dev/null 2>&1 || true
        \(relaunchBlock)
        """
    }

    static func runDetachedInstallScript(scriptURL: URL, requiresAdmin: Bool, userName: String?) throws {
        if !requiresAdmin {
            let process = Process()
            process.executableURL = URL(fileURLWithPath: "/bin/sh")
            process.arguments = [scriptURL.path]
            process.standardInput = nil
            process.standardOutput = FileHandle.nullDevice
            process.standardError = FileHandle.nullDevice
            do {
                try process.run()
            } catch {
                throw UpdateInstallerError.launchFailed(error.localizedDescription)
            }
            return
        }

        let shellCommand = "/bin/sh \(shellQuote(scriptURL.path)) >/dev/null 2>&1 &"
        let escapedForAppleScript = shellCommand
            .replacingOccurrences(of: "\\", with: "\\\\")
            .replacingOccurrences(of: "\"", with: "\\\"")
        let appleScript = "do shell script \"\(escapedForAppleScript)\" with administrator privileges"

        let result = try runProcess(
            executable: "/usr/bin/osascript",
            arguments: ["-e", appleScript]
        )
        if result.status != 0 {
            let lower = result.stderr.lowercased()
            if lower.contains("-128") || lower.contains("canceled") || lower.contains("cancelado") {
                throw UpdateInstallerError.cancelled
            }
            throw UpdateInstallerError.launchFailed(
                result.stderr.isEmpty ? "Permissão de administrador negada." : result.stderr
            )
        }
    }

    // MARK: - Private

    private static func bundleIdentifier(of appURL: URL) -> String? {
        let plistURL = appURL.appendingPathComponent("Contents/Info.plist")
        guard let data = try? Data(contentsOf: plistURL),
              let plist = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any] else {
            return nil
        }
        return plist["CFBundleIdentifier"] as? String
    }

    private static func runProcess(executable: String, arguments: [String]) throws -> (status: Int32, stderr: String) {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: executable)
        process.arguments = arguments
        let errPipe = Pipe()
        process.standardOutput = FileHandle.nullDevice
        process.standardError = errPipe
        try process.run()
        let data = errPipe.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        let stderr = String(data: data, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return (process.terminationStatus, stderr)
    }
}
