import Foundation

enum AppVersion {
    static let bundleID = "com.natanmendes.anotai"
    static let mcpPort = 4041
    static let current = "1.7.0"
    static let githubRepo = "NatanMendes0/AnotAI-macos"
    static let macZipName = macZipName(for: current)

    static func macZipName(for version: String) -> String {
        let tag = version.hasPrefix("v") ? version : "v" + version
        return "anotAI-\(tag).zip"
    }
}
