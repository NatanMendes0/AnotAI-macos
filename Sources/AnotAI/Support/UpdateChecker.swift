import Foundation
import AppKit

struct UpdateReleaseInfo: Equatable {
    let currentVersion: String
    let latestVersion: String
    let releaseName: String
    let releaseNotes: String
    let htmlURL: String
    let zipURL: String
    let zipName: String
}

enum UpdatePhase: Equatable {
    case idle
    case downloading(progress: Double)
    case preparing
    case installing
}

private enum UpdateDownloadTarget {
    case downloads(filename: String)
    case staging(zipURL: URL)
}

private struct PendingInstallContext {
    let stagingRoot: URL
    let targetURL: URL
    let requiresAdmin: Bool
    let terminateApp: @MainActor () -> Void
}

/// Checks GitHub Releases (`NatanMendes0/AnotAI-macos`) for new versions and installs or downloads updates.
@MainActor
final class UpdateChecker: NSObject, ObservableObject {
    @Published var availableUpdate: UpdateReleaseInfo?
    @Published var bannerDismissed = false
    @Published var checking = false
    @Published var upToDateMessage: String?
    @Published var errorMessage: String?
    @Published var downloading = false
    @Published var downloadProgress: Double = 0
    @Published var downloadedFileURL: URL?
    @Published var installPhase: UpdatePhase = .idle

    var isBusy: Bool {
        checking || installPhase != .idle || downloading
    }

    private var downloadTask: URLSessionDownloadTask?
    private nonisolated let downloadTarget = Atomic<UpdateDownloadTarget>(.downloads(filename: AppVersion.macZipName))
    private var pendingInstall: PendingInstallContext?

    func checkOnLaunch() {
        Task { await check(interactive: false) }
    }

    func check(interactive: Bool) async {
        guard !checking else { return }
        checking = true
        if interactive {
            upToDateMessage = nil
            errorMessage = nil
        }
        defer { checking = false }

        do {
            if let info = try await fetchLatestRelease() {
                if Self.isNewerVersion(info.latestVersion, than: AppVersion.current) {
                    availableUpdate = info
                    bannerDismissed = false
                } else {
                    availableUpdate = nil
                    if interactive {
                        upToDateMessage = "Você já está utilizando a versão mais recente (v\(AppVersion.current))."
                    }
                }
            } else if interactive {
                errorMessage = "Não foi possível obter informações da release."
            }
        } catch {
            if interactive {
                errorMessage = error.localizedDescription
            }
        }
    }

    func downloadUpdate() {
        guard let info = availableUpdate, !isBusy, let url = URL(string: info.zipURL) else { return }
        downloading = true
        downloadProgress = 0
        errorMessage = nil
        downloadedFileURL = nil
        pendingInstall = nil
        let filename = info.zipName.isEmpty ? AppVersion.macZipName : info.zipName
        downloadTarget.value = .downloads(filename: filename)
        installPhase = .downloading(progress: 0)

        let session = URLSession(configuration: .default, delegate: self, delegateQueue: nil)
        let task = session.downloadTask(with: url)
        downloadTask = task
        task.resume()
        session.finishTasksAndInvalidate()
    }

    func installUpdate(
        isRecording: Bool,
        currentBundleURL: URL = Bundle.main.bundleURL,
        terminateApp: @escaping @MainActor () -> Void = { NSApp.terminate(nil) }
    ) {
        guard let info = availableUpdate, !isBusy else { return }

        if isRecording {
            errorMessage = "Pare a gravação antes de instalar a atualização."
            return
        }

        switch UpdateInstaller.resolveTarget(bundleURL: currentBundleURL) {
        case .unsupported(let reason):
            errorMessage = reason
            return
        case .replaceBundle(let targetURL, let requiresAdmin):
            guard let url = URL(string: info.zipURL) else {
                errorMessage = "URL de download inválida."
                return
            }
            let stagingRoot = FileManager.default.temporaryDirectory
                .appendingPathComponent("anotai-update-\(UUID().uuidString)", isDirectory: true)
            do {
                try FileManager.default.createDirectory(at: stagingRoot, withIntermediateDirectories: true)
            } catch {
                errorMessage = error.localizedDescription
                return
            }

            let zipURL = stagingRoot.appendingPathComponent(info.zipName.isEmpty ? AppVersion.macZipName : info.zipName)
            errorMessage = nil
            downloadedFileURL = nil
            downloading = true
            downloadProgress = 0
            installPhase = .downloading(progress: 0)
            downloadTarget.value = .staging(zipURL: zipURL)
            pendingInstall = PendingInstallContext(
                stagingRoot: stagingRoot,
                targetURL: targetURL,
                requiresAdmin: requiresAdmin,
                terminateApp: terminateApp
            )

            let session = URLSession(configuration: .default, delegate: self, delegateQueue: nil)
            let task = session.downloadTask(with: url)
            downloadTask = task
            task.resume()
            session.finishTasksAndInvalidate()
        }
    }

    func openReleasePage() {
        let str = availableUpdate?.htmlURL ?? "https://github.com/\(AppVersion.githubRepo)/releases"
        if let url = URL(string: str) {
            NSWorkspace.shared.open(url)
        }
    }

    // MARK: - Helpers

    nonisolated static func isNewerVersion(_ candidate: String, than current: String) -> Bool {
        let parse: (String) -> [Int] = { s in
            s.trimmingCharacters(in: .whitespacesAndNewlines)
                .trimmingCharacters(in: CharacterSet(charactersIn: "vV"))
                .split(separator: ".")
                .map { Int($0.filter(\.isNumber)) ?? 0 }
        }
        var a = parse(candidate)
        var b = parse(current)
        let n = max(a.count, b.count)
        while a.count < n { a.append(0) }
        while b.count < n { b.append(0) }
        for i in 0..<n {
            if a[i] != b[i] { return a[i] > b[i] }
        }
        return false
    }

    private func fetchLatestRelease() async throws -> UpdateReleaseInfo? {
        let apiURL = URL(string: "https://api.github.com/repos/\(AppVersion.githubRepo)/releases/latest")!
        var req = URLRequest(url: apiURL, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 10)
        req.setValue("AnotAI-macOS/\(AppVersion.current)", forHTTPHeaderField: "User-Agent")

        let (data, resp) = try await URLSession.shared.data(for: req)
        let code = (resp as? HTTPURLResponse)?.statusCode ?? 0
        if code == 200,
           let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
           let tag = (json["tag_name"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines),
           !tag.isEmpty {
            let expectedZip = AppVersion.macZipName(for: tag)
            let assets = (json["assets"] as? [[String: Any]] ?? []).compactMap {
                asset -> (name: String, url: String)? in
                guard let name = asset["name"] as? String, name.hasSuffix(".zip"),
                      let url = asset["browser_download_url"] as? String else { return nil }
                return (name, url)
            }
            guard let zip = assets.first(where: { $0.name == expectedZip }) ?? assets.first else { return nil }
            let htmlURL = (json["html_url"] as? String) ?? "https://github.com/\(AppVersion.githubRepo)/releases"
            return UpdateReleaseInfo(
                currentVersion: AppVersion.current,
                latestVersion: tag,
                releaseName: (json["name"] as? String) ?? tag,
                releaseNotes: (json["body"] as? String) ?? "Atualizações e correções de estabilidade.",
                htmlURL: htmlURL,
                zipURL: zip.url,
                zipName: zip.name
            )
        }

        // Fallback via HTML redirect if GitHub API returns 403 rate limit
        let webURL = URL(string: "https://github.com/\(AppVersion.githubRepo)/releases/latest")!
        var wReq = URLRequest(url: webURL, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 10)
        wReq.setValue("AnotAI-macOS/\(AppVersion.current)", forHTTPHeaderField: "User-Agent")
        let (_, wResp) = try await URLSession.shared.data(for: wReq)
        if let finalURL = wResp.url?.absoluteString, finalURL.contains("/releases/tag/") {
            let tag = finalURL.components(separatedBy: "/releases/tag/").last?.trimmingCharacters(in: CharacterSet(charactersIn: "/ ")) ?? ""
            if !tag.isEmpty {
                let zipName = AppVersion.macZipName(for: tag)
                return UpdateReleaseInfo(
                    currentVersion: AppVersion.current,
                    latestVersion: tag,
                    releaseName: tag,
                    releaseNotes: "Nova versão disponível no GitHub Releases.",
                    htmlURL: finalURL,
                    zipURL: "https://github.com/\(AppVersion.githubRepo)/releases/download/\(tag)/\(zipName)",
                    zipName: zipName
                )
            }
        }
        return nil
    }

    private func finishStagedInstall(zipURL: URL, context: PendingInstallContext) {
        Task {
            await runStagedInstall(
                zipURL: zipURL,
                stagingRoot: context.stagingRoot,
                targetURL: context.targetURL,
                requiresAdmin: context.requiresAdmin,
                terminateApp: context.terminateApp
            )
        }
    }

    func runStagedInstall(
        zipURL: URL,
        stagingRoot: URL,
        targetURL: URL,
        requiresAdmin: Bool,
        isRecordingNow: @escaping @MainActor () -> Bool = {
            RecordingController.shared?.isRecording == true || RecordingController.shared?.isChangingCapture == true
        },
        terminateApp: @escaping @MainActor () -> Void = { NSApp.terminate(nil) }
    ) async {
        installPhase = .preparing
        let pid = ProcessInfo.processInfo.processIdentifier
        let userName = NSUserName()

        do {
            let scriptURL: URL = try await Task.detached(priority: .userInitiated) {
                let extractDir = stagingRoot.appendingPathComponent("extracted", isDirectory: true)
                try UpdateInstaller.extractZip(zipURL, to: extractDir)
                let appURL = try UpdateInstaller.findAppBundle(in: extractDir)
                try UpdateInstaller.validateAppBundle(appURL)
                UpdateInstaller.stripQuarantine(at: appURL)

                let script = UpdateInstaller.buildInstallScript(
                    pid: pid,
                    sourceApp: appURL,
                    targetApp: targetURL,
                    stagingRoot: stagingRoot,
                    userName: userName,
                    relaunch: true
                )
                let scriptFile = stagingRoot.appendingPathComponent("install-update.sh")
                try script.write(to: scriptFile, atomically: true, encoding: .utf8)
                try FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: scriptFile.path)
                return scriptFile
            }.value

            if isRecordingNow() {
                try? FileManager.default.removeItem(at: stagingRoot)
                pendingInstall = nil
                installPhase = .idle
                errorMessage = "Pare a gravação antes de instalar a atualização."
                return
            }

            installPhase = .installing
            NotificationCenter.default.post(name: .flushMeetingNotes, object: nil)
            RecordingController.shared?.store.flushNotes()

            try await Task.detached(priority: .userInitiated) {
                try UpdateInstaller.runDetachedInstallScript(
                    scriptURL: scriptURL,
                    requiresAdmin: requiresAdmin,
                    userName: userName
                )
            }.value

            if isRecordingNow() {
                pendingInstall = nil
                installPhase = .idle
                errorMessage = "Pare a gravação antes de instalar a atualização."
                return
            }

            pendingInstall = nil
            terminateApp()
        } catch let err as UpdateInstallerError where err == .cancelled {
            try? FileManager.default.removeItem(at: stagingRoot)
            pendingInstall = nil
            installPhase = .idle
            errorMessage = nil
        } catch {
            try? FileManager.default.removeItem(at: stagingRoot)
            pendingInstall = nil
            installPhase = .idle
            errorMessage = error.localizedDescription
        }
    }
}

extension UpdateChecker: URLSessionDownloadDelegate {
    nonisolated func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask,
                                didWriteData bytesWritten: Int64, totalBytesWritten: Int64,
                                totalBytesExpectedToWrite: Int64) {
        guard totalBytesExpectedToWrite > 0 else { return }
        let p = Double(totalBytesWritten) / Double(totalBytesExpectedToWrite)
        Task { @MainActor in
            self.downloadProgress = p
            if case .downloading = self.installPhase {
                self.installPhase = .downloading(progress: p)
            }
        }
    }

    nonisolated func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask,
                                didFinishDownloadingTo location: URL) {
        if let status = (downloadTask.response as? HTTPURLResponse)?.statusCode,
           !(200..<300).contains(status) {
            Task { @MainActor in
                if let pending = self.pendingInstall {
                    try? FileManager.default.removeItem(at: pending.stagingRoot)
                    self.pendingInstall = nil
                }
                self.downloading = false
                self.downloadProgress = 0
                self.downloadTask = nil
                self.installPhase = .idle
                self.errorMessage = "Não foi possível baixar a atualização (HTTP \(status))."
            }
            return
        }

        let target = downloadTarget.value
        let dest: URL
        switch target {
        case .downloads(let filename):
            let downloads = FileManager.default.urls(for: .downloadsDirectory, in: .userDomainMask).first
                ?? FileManager.default.homeDirectoryForCurrentUser
            dest = downloads.appendingPathComponent(filename)
        case .staging(let zipURL):
            dest = zipURL
        }

        let result: Result<URL, Error>
        do {
            try? FileManager.default.removeItem(at: dest)
            try FileManager.default.moveItem(at: location, to: dest)
            result = .success(dest)
        } catch {
            result = .failure(error)
        }

        Task { @MainActor in
            self.downloading = false
            self.downloadProgress = 1.0
            self.downloadTask = nil
            switch (target, result) {
            case (.downloads, .success(let url)):
                self.installPhase = .idle
                self.downloadedFileURL = url
                NSWorkspace.shared.activateFileViewerSelecting([url])
            case (.staging, .success(let url)):
                if let context = self.pendingInstall {
                    self.finishStagedInstall(zipURL: url, context: context)
                } else {
                    self.installPhase = .idle
                }
            case (_, .failure(let err)):
                if let pending = self.pendingInstall {
                    try? FileManager.default.removeItem(at: pending.stagingRoot)
                    self.pendingInstall = nil
                }
                self.installPhase = .idle
                self.errorMessage = err.localizedDescription
            }
        }
    }

    nonisolated func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
        guard let error, (error as NSError).code != NSURLErrorCancelled else { return }
        Task { @MainActor in
            if let pending = self.pendingInstall {
                try? FileManager.default.removeItem(at: pending.stagingRoot)
                self.pendingInstall = nil
            }
            self.downloading = false
            self.downloadProgress = 0
            self.downloadTask = nil
            self.installPhase = .idle
            self.errorMessage = error.localizedDescription
        }
    }
}
