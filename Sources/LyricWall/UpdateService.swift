import AppKit
import Foundation

struct GitHubReleaseInfo: Equatable {
    let version: String
    let tagName: String
    let title: String
    let notes: String
    let htmlURL: URL
    let assetName: String?
    let assetDownloadURL: URL?
    let assetSize: Int64?
    let publishedAt: Date?

    var canAutoInstall: Bool {
        assetDownloadURL != nil
    }
}

enum UpdateStatus: Equatable {
    case idle
    case checking
    case upToDate(lastChecked: Date)
    case noReleasesPublished
    case updateAvailable(GitHubReleaseInfo)
    case downloading(version: String, progress: Double)
    case installing(version: String)
    case error(String)
}

@MainActor
final class UpdateService: ObservableObject {
    static let shared = UpdateService()

    static let repoOwner = "DK-Marshmello1573"
    static let repoName = "LyricWall"
    static let releasesPageURL = URL(string: "https://github.com/\(repoOwner)/\(repoName)/releases")!
    private static let latestReleaseAPIURL = URL(string: "https://api.github.com/repos/\(repoOwner)/\(repoName)/releases/latest")!
    private static let lastCheckKey = "lastGitHubUpdateCheckTimestamp"
    private static let skippedVersionKey = "skippedGitHubReleaseVersion"

    @Published private(set) var status: UpdateStatus = .idle
    @Published private(set) var availableRelease: GitHubReleaseInfo?
    @Published private(set) var lastCheckedDate: Date?

    let currentVersion: String

    private var periodicTimer: Timer?
    private var activeTask: Task<Void, Never>?
    private var didStartAutoChecks = false

    private init() {
        let info = Bundle.main.infoDictionary
        self.currentVersion = (info?["CFBundleShortVersionString"] as? String)?
            .trimmingCharacters(in: .whitespacesAndNewlines) ?? "1.0.0"

        let ts = UserDefaults.standard.double(forKey: Self.lastCheckKey)
        if ts > 0 {
            self.lastCheckedDate = Date(timeIntervalSince1970: ts)
        }
    }

    var hasUpdateAvailable: Bool {
        availableRelease != nil
    }

    func startAutomaticChecks() {
        guard !didStartAutoChecks else { return }
        didStartAutoChecks = true

        // Perform a gentle delayed check shortly after launch so startup stays snappy
        DispatchQueue.main.asyncAfter(deadline: .now() + 5.0) { [weak self] in
            guard let self, AppSettings.shared.autoCheckForUpdates else { return }
            self.checkForUpdates(manual: false)
        }

        // Re-check every 6 hours while running
        periodicTimer?.invalidate()
        periodicTimer = Timer.scheduledTimer(withTimeInterval: 6 * 60 * 60, repeats: true) { [weak self] _ in
            Task { @MainActor in
                guard let self, AppSettings.shared.autoCheckForUpdates else { return }
                self.checkForUpdates(manual: false)
            }
        }
    }

    func stopAutomaticChecks() {
        periodicTimer?.invalidate()
        periodicTimer = nil
    }

    func checkForUpdates(manual: Bool) {
        switch status {
        case .checking, .downloading, .installing:
            return
        default:
            break
        }

        // For automatic checks, skip if we already checked within the last 30 minutes
        if !manual, let last = lastCheckedDate, Date().timeIntervalSince(last) < 30 * 60 {
            return
        }

        activeTask?.cancel()
        status = .checking

        activeTask = Task { [weak self] in
            guard let self else { return }
            do {
                let result = try await self.fetchLatestRelease()
                guard !Task.isCancelled else { return }

                let now = Date()
                self.lastCheckedDate = now
                UserDefaults.standard.set(now.timeIntervalSince1970, forKey: Self.lastCheckKey)

                guard let release = result else {
                    self.availableRelease = nil
                    self.status = manual ? .noReleasesPublished : .idle
                    return
                }

                if Self.isVersion(release.version, newerThan: self.currentVersion) {
                    let skipped = UserDefaults.standard.string(forKey: Self.skippedVersionKey)
                    if !manual && skipped == release.version {
                        self.availableRelease = nil
                        self.status = .upToDate(lastChecked: now)
                    } else {
                        self.availableRelease = release
                        self.status = .updateAvailable(release)
                    }
                } else {
                    self.availableRelease = nil
                    self.status = .upToDate(lastChecked: now)
                }
            } catch {
                guard !Task.isCancelled else { return }
                if manual {
                    self.status = .error(error.localizedDescription)
                } else {
                    // Stay quiet on automatic background check failures (e.g., offline)
                    self.status = self.availableRelease.map { .updateAvailable($0) } ?? .idle
                }
            }
        }
    }

    func skipCurrentUpdate() {
        guard let release = availableRelease else { return }
        UserDefaults.standard.set(release.version, forKey: Self.skippedVersionKey)
        availableRelease = nil
        status = .idle
    }

    func dismissTransientBanner() {
        switch status {
        case .error, .upToDate, .noReleasesPublished:
            status = availableRelease.map { .updateAvailable($0) } ?? .idle
        case .updateAvailable:
            availableRelease = nil
            status = .idle
        default:
            break
        }
    }

    func openReleasePage(_ url: URL? = nil) {
        NSWorkspace.shared.open(url ?? availableRelease?.htmlURL ?? Self.releasesPageURL)
    }

    func installAvailableUpdate() {
        guard let release = availableRelease else { return }
        guard let downloadURL = release.assetDownloadURL,
              let assetName = release.assetName else {
            openReleasePage(release.htmlURL)
            return
        }

        // Clear any previous skip flag for this version since user opted in
        UserDefaults.standard.removeObject(forKey: Self.skippedVersionKey)

        activeTask?.cancel()
        status = .downloading(version: release.version, progress: 0.0)

        activeTask = Task { [weak self] in
            guard let self else { return }
            let tempRoot = FileManager.default.temporaryDirectory
                .appendingPathComponent("LyricWall-Update-\(UUID().uuidString)", isDirectory: true)

            do {
                try FileManager.default.createDirectory(at: tempRoot, withIntermediateDirectories: true)
                let archiveURL = tempRoot.appendingPathComponent(assetName)

                // 1. Download release asset with live progress
                try await self.downloadFile(from: downloadURL, to: archiveURL, expectedSize: release.assetSize) { [weak self] progress in
                    Task { @MainActor [weak self] in
                        guard let self else { return }
                        if case .downloading = self.status {
                            self.status = .downloading(version: release.version, progress: progress)
                        }
                    }
                }

                guard !Task.isCancelled else {
                    try? FileManager.default.removeItem(at: tempRoot)
                    return
                }

                // 2. Extract, verify, and prepare in-place swap
                self.status = .installing(version: release.version)

                let targetAppURL = Bundle.main.bundleURL.standardizedFileURL
                let stagedAppURL = try await Task.detached(priority: .userInitiated) {
                    try Self.extractAndValidateApp(
                        from: archiveURL,
                        tempRoot: tempRoot,
                        expectedBundleID: Bundle.main.bundleIdentifier ?? "com.lyricwall.app"
                    )
                }.value

                guard !Task.isCancelled else {
                    try? FileManager.default.removeItem(at: tempRoot)
                    return
                }

                // 3. Launch detached updater script that waits for exit, swaps bundles, and relaunches
                try Self.launchSwapAndRelaunchScript(
                    currentPID: getpid(),
                    stagedApp: stagedAppURL,
                    targetApp: targetAppURL,
                    tempRoot: tempRoot
                )

                // Give the shell helper a brief moment to fork cleanly before exiting
                try? await Task.sleep(nanoseconds: 250_000_000)
                NSApp.terminate(nil)
            } catch {
                try? FileManager.default.removeItem(at: tempRoot)
                guard !Task.isCancelled else { return }
                self.status = .error("Update failed: \(error.localizedDescription)")
            }
        }
    }

    // MARK: - Networking

    private struct GHAsset: Decodable {
        let name: String
        let browser_download_url: String
        let size: Int64?
    }

    private struct GHRelease: Decodable {
        let tag_name: String
        let name: String?
        let body: String?
        let html_url: String
        let draft: Bool?
        let prerelease: Bool?
        let published_at: String?
        let assets: [GHAsset]
    }

    private func fetchLatestRelease() async throws -> GitHubReleaseInfo? {
        var req = URLRequest(url: Self.latestReleaseAPIURL, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 15)
        req.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        req.setValue("LyricWall/\(currentVersion)", forHTTPHeaderField: "User-Agent")

        let (data, response) = try await URLSession.shared.data(for: req)
        guard let http = response as? HTTPURLResponse else {
            throw UpdateError.network("Invalid response from GitHub.")
        }

        if http.statusCode == 404 {
            return nil
        }

        if http.statusCode == 403 {
            throw UpdateError.network("GitHub rate limit reached. Try again later.")
        }

        guard (200...299).contains(http.statusCode) else {
            throw UpdateError.network("GitHub returned status \(http.statusCode).")
        }

        let decoder = JSONDecoder()
        let raw = try decoder.decode(GHRelease.self, from: data)
        if raw.draft == true || raw.prerelease == true {
            return nil
        }

        guard let htmlURL = URL(string: raw.html_url) else {
            throw UpdateError.network("Invalid release URL.")
        }

        let version = Self.normalizedVersionString(from: raw.tag_name)
        let preferredAsset = Self.selectBestAsset(from: raw.assets)

        var publishedDate: Date? = nil
        if let dateStr = raw.published_at {
            let iso = ISO8601DateFormatter()
            publishedDate = iso.date(from: dateStr)
        }

        return GitHubReleaseInfo(
            version: version,
            tagName: raw.tag_name,
            title: (raw.name?.trimmingCharacters(in: .whitespacesAndNewlines)).flatMap { $0.isEmpty ? nil : $0 } ?? raw.tag_name,
            notes: raw.body?.trimmingCharacters(in: .whitespacesAndNewlines) ?? "",
            htmlURL: htmlURL,
            assetName: preferredAsset?.name,
            assetDownloadURL: preferredAsset.flatMap { URL(string: $0.browser_download_url) },
            assetSize: preferredAsset?.size,
            publishedAt: publishedDate
        )
    }

    private func downloadFile(
        from url: URL,
        to destination: URL,
        expectedSize: Int64?,
        onProgress: @escaping @Sendable (Double) -> Void
    ) async throws {
        var req = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 180)
        req.setValue("LyricWall/\(currentVersion)", forHTTPHeaderField: "User-Agent")

        let tempFileURL: URL = try await withCheckedThrowingContinuation { continuation in
            final class Box: @unchecked Sendable {
                var observation: NSKeyValueObservation?
                var lastReported: Double = -1
            }
            let box = Box()

            let task = URLSession.shared.downloadTask(with: req) { location, response, error in
                box.observation?.invalidate()
                box.observation = nil

                if let error {
                    continuation.resume(throwing: error)
                    return
                }
                guard let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode),
                      let location else {
                    continuation.resume(throwing: UpdateError.network("Failed to download release archive."))
                    return
                }
                do {
                    if FileManager.default.fileExists(atPath: destination.path) {
                        try FileManager.default.removeItem(at: destination)
                    }
                    try FileManager.default.moveItem(at: location, to: destination)
                    onProgress(1.0)
                    continuation.resume(returning: destination)
                } catch {
                    continuation.resume(throwing: error)
                }
            }

            box.observation = task.progress.observe(\.fractionCompleted, options: [.new]) { progress, _ in
                let total = expectedSize ?? 0
                let rawFrac = progress.fractionCompleted
                let computed: Double
                if rawFrac > 0 && rawFrac <= 1.0 {
                    computed = rawFrac
                } else if total > 0 {
                    computed = min(1.0, Double(task.countOfBytesReceived) / Double(total))
                } else {
                    return
                }
                if computed - box.lastReported >= 0.01 {
                    box.lastReported = computed
                    onProgress(computed)
                }
            }

            task.resume()
        }
        _ = tempFileURL
    }

    // MARK: - Asset Selection & Extraction

    private static func selectBestAsset(from assets: [GHAsset]) -> GHAsset? {
        let lowerName = { (a: GHAsset) in a.name.lowercased() }
        // 1. Prefer LyricWall .dmg
        if let dmg = assets.first(where: { lowerName($0).hasSuffix(".dmg") && lowerName($0).contains("lyricwall") }) {
            return dmg
        }
        // 2. Any .dmg
        if let dmg = assets.first(where: { lowerName($0).hasSuffix(".dmg") }) {
            return dmg
        }
        // 3. LyricWall .zip
        if let zip = assets.first(where: { lowerName($0).hasSuffix(".zip") && lowerName($0).contains("lyricwall") }) {
            return zip
        }
        // 4. Any .zip
        if let zip = assets.first(where: { lowerName($0).hasSuffix(".zip") }) {
            return zip
        }
        return nil
    }

    nonisolated private static func extractAndValidateApp(
        from archiveURL: URL,
        tempRoot: URL,
        expectedBundleID: String
    ) throws -> URL {
        let fm = FileManager.default
        let stagedAppURL = tempRoot.appendingPathComponent("Staged/LyricWall.app", isDirectory: true)
        try fm.createDirectory(at: stagedAppURL.deletingLastPathComponent(), withIntermediateDirectories: true)

        let ext = archiveURL.pathExtension.lowercased()
        if ext == "dmg" {
            let mountDir = tempRoot.appendingPathComponent("mount", isDirectory: true)
            try fm.createDirectory(at: mountDir, withIntermediateDirectories: true)

            let attach = try runProcess(
                "/usr/bin/hdiutil",
                arguments: ["attach", "-nobrowse", "-readonly", "-noverify", "-mountpoint", mountDir.path, archiveURL.path]
            )
            guard attach.status == 0 else {
                throw UpdateError.install("Could not mount downloaded disk image.")
            }

            defer {
                _ = try? runProcess("/usr/bin/hdiutil", arguments: ["detach", mountDir.path, "-force"])
            }

            guard let appInDMG = findAppBundle(in: mountDir) else {
                throw UpdateError.install("No LyricWall.app found inside the release DMG.")
            }

            let copy = try runProcess("/usr/bin/ditto", arguments: [appInDMG.path, stagedAppURL.path])
            guard copy.status == 0 else {
                throw UpdateError.install("Could not copy app bundle from disk image.")
            }
        } else if ext == "zip" {
            let extractDir = tempRoot.appendingPathComponent("extracted", isDirectory: true)
            try fm.createDirectory(at: extractDir, withIntermediateDirectories: true)

            let unzip = try runProcess("/usr/bin/ditto", arguments: ["-xk", archiveURL.path, extractDir.path])
            guard unzip.status == 0 else {
                throw UpdateError.install("Could not extract release archive.")
            }

            guard let appInZip = findAppBundle(in: extractDir) else {
                throw UpdateError.install("No LyricWall.app found inside the release archive.")
            }

            try fm.moveItem(at: appInZip, to: stagedAppURL)
        } else {
            throw UpdateError.install("Unsupported release file format (.\(ext)).")
        }

        // Strip quarantine so ad-hoc signed releases launch seamlessly after updating
        _ = try? runProcess("/usr/bin/xattr", arguments: ["-dr", "com.apple.quarantine", stagedAppURL.path])

        // Validate Info.plist and main executable
        let infoPlistURL = stagedAppURL.appendingPathComponent("Contents/Info.plist")
        guard fm.fileExists(atPath: infoPlistURL.path),
              let plistData = try? Data(contentsOf: infoPlistURL),
              let plist = try? PropertyListSerialization.propertyList(from: plistData, format: nil) as? [String: Any],
              let bundleID = plist["CFBundleIdentifier"] as? String else {
            throw UpdateError.install("Downloaded app bundle is missing a valid Info.plist.")
        }

        guard bundleID == expectedBundleID || bundleID == "com.lyricwall.app" else {
            throw UpdateError.install("Downloaded app bundle ID mismatch (\(bundleID)).")
        }

        let execName = (plist["CFBundleExecutable"] as? String) ?? "LyricWall"
        let execURL = stagedAppURL.appendingPathComponent("Contents/MacOS/\(execName)")
        guard fm.isExecutableFile(atPath: execURL.path) else {
            throw UpdateError.install("Downloaded app executable is missing or not runnable.")
        }

        return stagedAppURL
    }

    nonisolated private static func findAppBundle(in directory: URL) -> URL? {
        let fm = FileManager.default
        if let topLevel = try? fm.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil, options: [.skipsHiddenFiles]) {
            if let exact = topLevel.first(where: { $0.lastPathComponent.lowercased() == "lyricwall.app" }) {
                return exact
            }
            if let anyApp = topLevel.first(where: { $0.pathExtension.lowercased() == "app" }) {
                return anyApp
            }
        }
        // Fallback: search one level deeper (for nested zip folders)
        if let enumerator = fm.enumerator(at: directory, includingPropertiesForKeys: nil, options: [.skipsHiddenFiles, .skipsPackageDescendants]) {
            for case let url as URL in enumerator {
                if url.pathExtension.lowercased() == "app" {
                    return url
                }
            }
        }
        return nil
    }

    nonisolated private static func launchSwapAndRelaunchScript(
        currentPID: pid_t,
        stagedApp: URL,
        targetApp: URL,
        tempRoot: URL
    ) throws {
        // Ensure we target an actual .app bundle
        guard targetApp.pathExtension.lowercased() == "app" else {
            throw UpdateError.install("Cannot determine installed app bundle location.")
        }

        let parentDir = targetApp.deletingLastPathComponent()
        let needsAdmin = !FileManager.default.isWritableFile(atPath: parentDir.path) ||
                         (FileManager.default.fileExists(atPath: targetApp.path) && !FileManager.default.isWritableFile(atPath: targetApp.path))

        let scriptURL = tempRoot.appendingPathComponent("apply_update.sh")
        let backupApp = parentDir.appendingPathComponent(".\(targetApp.lastPathComponent).backup-\(UUID().uuidString)")

        let qStaged = shellQuote(stagedApp.path)
        let qTarget = shellQuote(targetApp.path)
        let qBackup = shellQuote(backupApp.path)
        let qTemp = shellQuote(tempRoot.path)

        let swapCommands: String
        if needsAdmin {
            let inner = "rm -rf \(qBackup) && (mv \(qTarget) \(qBackup) || true) && ditto \(qStaged) \(qTarget) && xattr -dr com.apple.quarantine \(qTarget) 2>/dev/null || true && rm -rf \(qBackup)"
            let escapedInner = inner.replacingOccurrences(of: "\\", with: "\\\\").replacingOccurrences(of: "\"", with: "\\\"")
            swapCommands = """
            /usr/bin/osascript -e "do shell script \\"\(escapedInner)\\" with administrator privileges"
            if [ $? -ne 0 ]; then
                rm -rf \(qTemp)
                exit 1
            fi
            """
        } else {
            swapCommands = """
            rm -rf \(qBackup)
            if [ -e \(qTarget) ]; then
                mv \(qTarget) \(qBackup)
            fi
            if /usr/bin/ditto \(qStaged) \(qTarget); then
                /usr/bin/xattr -dr com.apple.quarantine \(qTarget) 2>/dev/null || true
                rm -rf \(qBackup)
            else
                if [ -e \(qBackup) ]; then
                    mv \(qBackup) \(qTarget)
                fi
                rm -rf \(qTemp)
                exit 1
            fi
            """
        }

        let script = """
        #!/bin/bash
        # Wait for the running LyricWall instance to exit cleanly
        for _ in $(seq 1 60); do
            if ! kill -0 \(currentPID) 2>/dev/null; then
                break
            fi
            sleep 0.25
        done

        \(swapCommands)

        # Relaunch updated LyricWall
        /usr/bin/open \(qTarget)

        # Clean up staging directory
        rm -rf \(qTemp)
        """

        try script.write(to: scriptURL, atomically: true, encoding: .utf8)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: scriptURL.path)

        let proc = Process()
        proc.executableURL = URL(fileURLWithPath: "/bin/bash")
        proc.arguments = [scriptURL.path]
        proc.standardOutput = FileHandle.nullDevice
        proc.standardError = FileHandle.nullDevice
        proc.standardInput = FileHandle.nullDevice
        try proc.run()
    }

    nonisolated private static func shellQuote(_ path: String) -> String {
        "'" + path.replacingOccurrences(of: "'", with: "'\\''") + "'"
    }

    nonisolated private static func runProcess(_ executable: String, arguments: [String]) throws -> (status: Int32, output: String) {
        let proc = Process()
        proc.executableURL = URL(fileURLWithPath: executable)
        proc.arguments = arguments
        let pipe = Pipe()
        proc.standardOutput = pipe
        proc.standardError = pipe
        try proc.run()
        proc.waitUntilExit()
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        let out = String(data: data, encoding: .utf8) ?? ""
        return (proc.terminationStatus, out)
    }

    // MARK: - Semantic Version Comparison

    static func normalizedVersionString(from tag: String) -> String {
        var trimmed = tag.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.hasPrefix("v") || trimmed.hasPrefix("V") {
            trimmed.removeFirst()
        }
        return trimmed
    }

    static func isVersion(_ candidate: String, newerThan current: String) -> Bool {
        let lhs = numericComponents(from: candidate)
        let rhs = numericComponents(from: current)
        let count = max(lhs.count, rhs.count)
        for i in 0..<count {
            let a = i < lhs.count ? lhs[i] : 0
            let b = i < rhs.count ? rhs[i] : 0
            if a != b {
                return a > b
            }
        }
        return false
    }

    private static func numericComponents(from raw: String) -> [Int] {
        let cleaned = normalizedVersionString(from: raw)
        // Strip pre-release/build suffixes (e.g. "1.2.0-beta.1" -> "1.2.0")
        let core = cleaned.split(whereSeparator: { $0 == "-" || $0 == "+" }).first.map(String.init) ?? cleaned
        return core.split(separator: ".").map { part in
            let digits = part.prefix(while: { $0.isNumber })
            return Int(digits) ?? 0
        }
    }
}

private enum UpdateError: LocalizedError {
    case network(String)
    case install(String)

    var errorDescription: String? {
        switch self {
        case .network(let msg), .install(let msg):
            return msg
        }
    }
}
