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
        let home = URL(fileURLWithPath: "/Users/natan", isDirectory: true)
        let userApp = home.appendingPathComponent("Applications/AnotAI.app")
        let systemApp = URL(fileURLWithPath: "/Applications/AnotAI.app")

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

        let translocated = URL(fileURLWithPath: "/private/var/folders/xx/yy/T/AppTranslocation/1234/d/AnotAI.app")
        #expect(
            UpdateInstaller.resolveTarget(
                bundleURL: translocated,
                isWritableDirectory: { _ in false },
                homeDirectory: home
            ) == .replaceBundle(url: userApp, requiresAdmin: false)
        )

        let dmgApp = URL(fileURLWithPath: "/Volumes/AnotAI/AnotAI.app")
        #expect(
            UpdateInstaller.resolveTarget(
                bundleURL: dmgApp,
                isWritableDirectory: { _ in false },
                homeDirectory: home
            ) == .replaceBundle(url: userApp, requiresAdmin: false)
        )

        let cliBinary = URL(fileURLWithPath: "/tmp/.build/debug/AnotAI")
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

        let sleeper = Process()
        sleeper.executableURL = URL(fileURLWithPath: "/bin/sleep")
        sleeper.arguments = ["0.2"]
        try sleeper.run()

        let script = UpdateInstaller.buildInstallScript(
            pid: sleeper.processIdentifier,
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
        sleeper.waitUntilExit()

        #expect(runner.terminationStatus == 0)
        let versionFile = targetApp.appendingPathComponent("Contents/Resources/version.txt")
        let content = try String(contentsOf: versionFile, encoding: .utf8)
        #expect(content == "v2")
        #expect(!FileManager.default.fileExists(atPath: stagingDir.path))
        let backupPath = "\(targetApp.path).backup.\(sleeper.processIdentifier)"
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
}
