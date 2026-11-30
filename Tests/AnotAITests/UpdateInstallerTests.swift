import Testing
import Foundation
@testable import AnotAI

@Suite(.serialized)
struct UpdateInstallerTests {
    private func makeTempDir(prefix: String) throws -> URL {
        let dir = FileManager.default.temporaryDirectory
            .appendingPathComponent("\(prefix)-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    private func createDummyBundle(
        at appURL: URL,
        bundleID: String = AppVersion.bundleID,
        includeExecutable: Bool = true,
        markerText: String? = nil
    ) throws {
        let contents = appURL.appendingPathComponent("Contents", isDirectory: true)
        let macOS = contents.appendingPathComponent("MacOS", isDirectory: true)
        let resources = contents.appendingPathComponent("Resources", isDirectory: true)
        try FileManager.default.createDirectory(at: macOS, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: resources, withIntermediateDirectories: true)

        let plist: [String: Any] = [
            "CFBundleIdentifier": bundleID,
            "CFBundleExecutable": "AnotAI",
            "CFBundleShortVersionString": "1.7.3",
        ]
        let plistData = try PropertyListSerialization.data(fromPropertyList: plist, format: .xml, options: 0)
        try plistData.write(to: contents.appendingPathComponent("Info.plist"))

        if includeExecutable {
            let exeURL = macOS.appendingPathComponent("AnotAI")
            try "#!/bin/sh\nexit 0\n".write(to: exeURL, atomically: true, encoding: .utf8)
            try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: exeURL.path)
        }

        if let markerText {
            try markerText.write(
                to: resources.appendingPathComponent("version.txt"),
                atomically: true,
                encoding: .utf8
            )
        }
    }

    @Test func resolveTargetHandlesStandardTranslocatedReadOnlyAndCLI() {
        let home = URL(fileURLWithPath: "/tmp/anotai-test-home", isDirectory: true)
        let userApp = home
            .appendingPathComponent("Applications", isDirectory: true)
            .appendingPathComponent("AnotAI.app", isDirectory: false)
        let systemApp = URL(fileURLWithPath: "/Applications/AnotAI.app", isDirectory: false)

        #expect(
            UpdateInstaller.resolveTarget(
                bundleURL: userApp,
                isWritableDirectory: { _ in true },
                homeDirectory: home
            ) == .replaceBundle(url: userApp, requiresAdmin: false)
        )

        #expect(
            UpdateInstaller.resolveTarget(
                bundleURL: systemApp,
                isWritableDirectory: { _ in true },
                homeDirectory: home
            ) == .replaceBundle(url: systemApp, requiresAdmin: false)
        )

        #expect(
            UpdateInstaller.resolveTarget(
                bundleURL: systemApp,
                isWritableDirectory: { _ in false },
                homeDirectory: home
            ) == .replaceBundle(url: systemApp, requiresAdmin: true)
        )

        let translocated = URL(
            fileURLWithPath: "/private/var/folders/xx/yy/T/AppTranslocation/1234/d/AnotAI.app",
            isDirectory: false
        )
        #expect(
            UpdateInstaller.resolveTarget(
                bundleURL: translocated,
                isWritableDirectory: { _ in false },
                homeDirectory: home
            ) == .replaceBundle(url: userApp, requiresAdmin: false)
        )

        let dmgApp = URL(fileURLWithPath: "/Volumes/AnotAI/AnotAI.app", isDirectory: false)
        #expect(
            UpdateInstaller.resolveTarget(
                bundleURL: dmgApp,
                isWritableDirectory: { _ in false },
                homeDirectory: home
            ) == .replaceBundle(url: userApp, requiresAdmin: false)
        )

        let cliBinary = URL(fileURLWithPath: "/tmp/.build/debug/AnotAI", isDirectory: false)
        if case .unsupported = UpdateInstaller.resolveTarget(
            bundleURL: cliBinary,
            isWritableDirectory: { _ in true },
            homeDirectory: home
        ) {
            // Expected
        } else {
            Issue.record("Expected .unsupported for non-.app binary")
        }
    }

    @Test func validateAppBundleAcceptsValidAndRejectsInvalidBundles() throws {
        let root = try makeTempDir(prefix: "anotai-validate")
        defer { try? FileManager.default.removeItem(at: root) }

        let validApp = root.appendingPathComponent("Valid.app")
        try createDummyBundle(at: validApp)
        try UpdateInstaller.validateAppBundle(validApp, verifyCodeSignature: false)

        let wrongIDApp = root.appendingPathComponent("WrongID.app")
        try createDummyBundle(at: wrongIDApp, bundleID: "com.example.other")
        #expect(throws: Error.self) {
            try UpdateInstaller.validateAppBundle(wrongIDApp, verifyCodeSignature: false)
        }

        let noExeApp = root.appendingPathComponent("NoExe.app")
        try createDummyBundle(at: noExeApp, includeExecutable: false)
        #expect(throws: Error.self) {
            try UpdateInstaller.validateAppBundle(noExeApp, verifyCodeSignature: false)
        }
    }

    @Test func shellQuoteEscapesSpacesAndSingleQuotes() {
        #expect(
            UpdateInstaller.shellQuote("/Users/O'Connor/My Apps/AnotAI.app")
                == "'/Users/O'\\''Connor/My Apps/AnotAI.app'"
        )
    }

    @Test func installScriptReplacesDummyAppAndCleansUpAfterProcessExit() throws {
        let root = try makeTempDir(prefix: "anotai-script")
        defer { try? FileManager.default.removeItem(at: root) }

        let appsDir = root.appendingPathComponent("Test Apps", isDirectory: true)
        let stagingDir = root.appendingPathComponent("staging dir", isDirectory: true)
        try FileManager.default.createDirectory(at: appsDir, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: stagingDir, withIntermediateDirectories: true)

        let targetApp = appsDir.appendingPathComponent("AnotAI.app")
        let sourceApp = stagingDir.appendingPathComponent("AnotAI.app")
        try createDummyBundle(at: targetApp, markerText: "v1")
        try createDummyBundle(at: sourceApp, markerText: "v2")

        let spawner = Process()
        spawner.executableURL = URL(fileURLWithPath: "/bin/sh")
        spawner.arguments = ["-c", "/bin/sleep 0.25 </dev/null >/dev/null 2>&1 & echo $!"]
        let pidPipe = Pipe()
        spawner.standardOutput = pidPipe
        try spawner.run()
        let pidData = pidPipe.fileHandleForReading.readDataToEndOfFile()
        spawner.waitUntilExit()
        #expect(spawner.terminationStatus == 0)
        let pidString = String(data: pidData, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let sleeperPID = try #require(Int32(pidString))

        let script = UpdateInstaller.buildInstallScript(
            pid: sleeperPID,
            sourceApp: sourceApp,
            targetApp: targetApp,
            stagingRoot: stagingDir,
            userName: nil,
            relaunch: false
        )
        let scriptURL = root.appendingPathComponent("install.sh")
        try script.write(to: scriptURL, atomically: true, encoding: .utf8)

        let runner = Process()
        runner.executableURL = URL(fileURLWithPath: "/bin/sh")
        runner.arguments = [scriptURL.path]
        try runner.run()
        runner.waitUntilExit()

        #expect(runner.terminationStatus == 0)
        let versionFile = targetApp.appendingPathComponent("Contents/Resources/version.txt")
        let content = try String(contentsOf: versionFile, encoding: .utf8)
        #expect(content == "v2")
        #expect(!FileManager.default.fileExists(atPath: stagingDir.path))
        let backupPath = "\(targetApp.path).backup.\(sleeperPID)"
        #expect(!FileManager.default.fileExists(atPath: backupPath))
    }

    @Test func installScriptRollsBackOnFailure() throws {
        let root = try makeTempDir(prefix: "anotai-rollback")
        defer { try? FileManager.default.removeItem(at: root) }

        let appsDir = root.appendingPathComponent("Apps", isDirectory: true)
        let stagingDir = root.appendingPathComponent("staging", isDirectory: true)
        try FileManager.default.createDirectory(at: appsDir, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: stagingDir, withIntermediateDirectories: true)

        let targetApp = appsDir.appendingPathComponent("AnotAI.app")
        let missingSource = stagingDir.appendingPathComponent("Missing.app")
        try createDummyBundle(at: targetApp, markerText: "v1-intact")

        let script = UpdateInstaller.buildInstallScript(
            pid: 999_999,
            sourceApp: missingSource,
            targetApp: targetApp,
            stagingRoot: stagingDir,
            userName: nil,
            relaunch: false
        )
        let scriptURL = root.appendingPathComponent("install.sh")
        try script.write(to: scriptURL, atomically: true, encoding: .utf8)

        let runner = Process()
        runner.executableURL = URL(fileURLWithPath: "/bin/sh")
        runner.arguments = [scriptURL.path]
        try runner.run()
        runner.waitUntilExit()

        #expect(runner.terminationStatus != 0)
        let versionFile = targetApp.appendingPathComponent("Contents/Resources/version.txt")
        let content = try String(contentsOf: versionFile, encoding: .utf8)
        #expect(content == "v1-intact")
    }

    @Test func installUpdateBlocksWhileRecording() async {
        await MainActor.run {
            let checker = UpdateChecker()
            checker.availableUpdate = UpdateReleaseInfo(
                currentVersion: "1.7.2",
                latestVersion: "v1.7.3",
                releaseName: "AnotAI v1.7.3",
                releaseNotes: "Notas",
                htmlURL: "https://example.com",
                zipURL: "https://example.com/anotAI-v1.7.3.zip",
                zipName: "anotAI-v1.7.3.zip"
            )
            var terminated = false
            checker.installUpdate(
                isRecording: true,
                currentBundleURL: URL(fileURLWithPath: "/Users/natan/Applications/AnotAI.app"),
                terminateApp: { terminated = true }
            )
            #expect(checker.installPhase == .idle)
            #expect(checker.errorMessage?.localizedCaseInsensitiveContains("gravação") == true)
            #expect(!terminated)
        }
    }

    @Test func installUpdateRejectsNonAppBundle() async {
        await MainActor.run {
            let checker = UpdateChecker()
            checker.availableUpdate = UpdateReleaseInfo(
                currentVersion: "1.7.2",
                latestVersion: "v1.7.3",
                releaseName: "AnotAI v1.7.3",
                releaseNotes: "Notas",
                htmlURL: "https://example.com",
                zipURL: "https://example.com/anotAI-v1.7.3.zip",
                zipName: "anotAI-v1.7.3.zip"
            )
            var terminated = false
            checker.installUpdate(
                isRecording: false,
                currentBundleURL: URL(fileURLWithPath: "/tmp/AnotAI"),
                terminateApp: { terminated = true }
            )
            #expect(checker.installPhase == .idle)
            #expect(checker.errorMessage != nil)
            #expect(!terminated)
        }
    }

    @Test func buildInstallScriptElevatedRelaunchUsesLaunchctlWithoutRootFallback() {
        let script = UpdateInstaller.buildInstallScript(
            pid: 1234,
            sourceApp: URL(fileURLWithPath: "/tmp/src/AnotAI.app"),
            targetApp: URL(fileURLWithPath: "/Applications/AnotAI.app"),
            stagingRoot: URL(fileURLWithPath: "/tmp/src"),
            userName: "natan",
            relaunch: true
        )
        #expect(script.contains("launchctl asuser"))
        #expect(script.contains("/usr/bin/sudo -u 'natan' -H /usr/bin/open -n"))
        #expect(!script.contains("/usr/bin/su -l"))
    }

    @Test func extractZipFindAppAndValidateCodeSignature() throws {
        let root = try makeTempDir(prefix: "anotai-zip")
        defer { try? FileManager.default.removeItem(at: root) }

        // 1. Valid signed bundle inside 1-level nested folder in zip
        let srcParent = root.appendingPathComponent("src/Nested", isDirectory: true)
        try FileManager.default.createDirectory(at: srcParent, withIntermediateDirectories: true)
        let app = srcParent.appendingPathComponent("AnotAI.app")
        try createDummyBundle(at: app, markerText: "signed")

        let sign = Process()
        sign.executableURL = URL(fileURLWithPath: "/usr/bin/codesign")
        sign.arguments = ["--force", "--sign", "-", app.path]
        try sign.run()
        sign.waitUntilExit()
        #expect(sign.terminationStatus == 0)

        let zipURL = root.appendingPathComponent("valid.zip")
        let zipProc = Process()
        zipProc.executableURL = URL(fileURLWithPath: "/usr/bin/ditto")
        zipProc.arguments = ["-c", "-k", "--sequesterRsrc", "--keepParent", srcParent.path, zipURL.path]
        try zipProc.run()
        zipProc.waitUntilExit()
        #expect(zipProc.terminationStatus == 0)

        let extracted = root.appendingPathComponent("extracted", isDirectory: true)
        try UpdateInstaller.extractZip(zipURL, to: extracted)
        let foundApp = try UpdateInstaller.findAppBundle(in: extracted)
        try UpdateInstaller.validateAppBundle(foundApp, verifyCodeSignature: true)

        // Tamper with signed bundle -> codesign verify must reject
        try "tampered".write(
            to: foundApp.appendingPathComponent("Contents/Resources/version.txt"),
            atomically: true,
            encoding: .utf8
        )
        #expect(throws: Error.self) {
            try UpdateInstaller.validateAppBundle(foundApp, verifyCodeSignature: true)
        }

        // 2. Empty zip without .app -> appBundleNotFound
        let emptyDir = root.appendingPathComponent("empty", isDirectory: true)
        try FileManager.default.createDirectory(at: emptyDir, withIntermediateDirectories: true)
        try "hello".write(to: emptyDir.appendingPathComponent("readme.txt"), atomically: true, encoding: .utf8)
        let noAppZip = root.appendingPathComponent("noapp.zip")
        let noAppProc = Process()
        noAppProc.executableURL = URL(fileURLWithPath: "/usr/bin/ditto")
        noAppProc.arguments = ["-c", "-k", emptyDir.path, noAppZip.path]
        try noAppProc.run()
        noAppProc.waitUntilExit()
        let extractedNoApp = root.appendingPathComponent("extracted-noapp", isDirectory: true)
        try UpdateInstaller.extractZip(noAppZip, to: extractedNoApp)
        #expect(throws: UpdateInstallerError.appBundleNotFound) {
            _ = try UpdateInstaller.findAppBundle(in: extractedNoApp)
        }

        // 3. Corrupt zip -> extractionFailed
        let corruptZip = root.appendingPathComponent("corrupt.zip")
        try Data("not a zip".utf8).write(to: corruptZip)
        #expect(throws: Error.self) {
            try UpdateInstaller.extractZip(corruptZip, to: root.appendingPathComponent("bad-out"))
        }
    }

    @Test func installScriptHandlesApostrophePath() throws {
        let root = try makeTempDir(prefix: "anotai-apostrophe")
        defer { try? FileManager.default.removeItem(at: root) }

        let appsDir = root.appendingPathComponent("O'Connor Apps", isDirectory: true)
        let stagingDir = root.appendingPathComponent("staging 'dir'", isDirectory: true)
        try FileManager.default.createDirectory(at: appsDir, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: stagingDir, withIntermediateDirectories: true)

        let targetApp = appsDir.appendingPathComponent("AnotAI.app")
        let sourceApp = stagingDir.appendingPathComponent("AnotAI.app")
        try createDummyBundle(at: targetApp, markerText: "v1")
        try createDummyBundle(at: sourceApp, markerText: "v2-apostrophe")

        let script = UpdateInstaller.buildInstallScript(
            pid: 999_999,
            sourceApp: sourceApp,
            targetApp: targetApp,
            stagingRoot: stagingDir,
            userName: nil,
            relaunch: false
        )
        let scriptURL = root.appendingPathComponent("install.sh")
        try script.write(to: scriptURL, atomically: true, encoding: .utf8)

        let runner = Process()
        runner.executableURL = URL(fileURLWithPath: "/bin/sh")
        runner.arguments = [scriptURL.path]
        try runner.run()
        runner.waitUntilExit()

        #expect(runner.terminationStatus == 0)
        let content = try String(contentsOf: targetApp.appendingPathComponent("Contents/Resources/version.txt"), encoding: .utf8)
        #expect(content == "v2-apostrophe")
    }

    @Test func finishStagedInstallAbortsIfRecordingStartsMidUpdateAndCleansStaging() async throws {
        let root = try makeTempDir(prefix: "anotai-midrec")
        defer { try? FileManager.default.removeItem(at: root) }

        let stagingDir = root.appendingPathComponent("staging", isDirectory: true)
        try FileManager.default.createDirectory(at: stagingDir, withIntermediateDirectories: true)
        let appSource = root.appendingPathComponent("src/AnotAI.app", isDirectory: true)
        try createDummyBundle(at: appSource, markerText: "v2")
        let sign = Process()
        sign.executableURL = URL(fileURLWithPath: "/usr/bin/codesign")
        sign.arguments = ["--force", "--sign", "-", appSource.path]
        try sign.run()
        sign.waitUntilExit()

        let zipURL = stagingDir.appendingPathComponent("anotAI-v1.7.3.zip")
        let zipProc = Process()
        zipProc.executableURL = URL(fileURLWithPath: "/usr/bin/ditto")
        zipProc.arguments = ["-c", "-k", "--sequesterRsrc", "--keepParent", appSource.path, zipURL.path]
        try zipProc.run()
        zipProc.waitUntilExit()

        let targetApp = root.appendingPathComponent("Apps/AnotAI.app")

        let terminated = Atomic<Bool>(false)
        let checker = await MainActor.run { UpdateChecker() }
        await checker.runStagedInstall(
            zipURL: zipURL,
            stagingRoot: stagingDir,
            targetURL: targetApp,
            requiresAdmin: false,
            isRecordingNow: { true },
            terminateApp: { terminated.value = true }
        )

        await MainActor.run {
            #expect(checker.installPhase == .idle)
            #expect(checker.errorMessage?.localizedCaseInsensitiveContains("gravação") == true)
            #expect(!terminated.value)
            #expect(!FileManager.default.fileExists(atPath: stagingDir.path))
            #expect(!FileManager.default.fileExists(atPath: targetApp.path))
        }
    }

    @Test func finishStagedInstallCleansStagingWhenZipIsCorrupt() async throws {
        let root = try makeTempDir(prefix: "anotai-corrupt")
        defer { try? FileManager.default.removeItem(at: root) }

        let stagingDir = root.appendingPathComponent("staging", isDirectory: true)
        try FileManager.default.createDirectory(at: stagingDir, withIntermediateDirectories: true)
        let badZip = stagingDir.appendingPathComponent("bad.zip")
        try Data("invalid zip".utf8).write(to: badZip)

        let checker = await MainActor.run { UpdateChecker() }
        let terminated = Atomic<Bool>(false)
        await checker.runStagedInstall(
            zipURL: badZip,
            stagingRoot: stagingDir,
            targetURL: root.appendingPathComponent("Apps/AnotAI.app"),
            requiresAdmin: false,
            isRecordingNow: { false },
            terminateApp: { terminated.value = true }
        )

        await MainActor.run {
            #expect(checker.installPhase == .idle)
            #expect(checker.errorMessage != nil)
            #expect(!terminated.value)
            #expect(!FileManager.default.fileExists(atPath: stagingDir.path))
        }
    }
}
