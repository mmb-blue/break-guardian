import AppKit
import CryptoKit
import Foundation

struct AppUpdateStatus {
    let currentVersion: String
    let latestVersion: String
    let updateAvailable: Bool
    let state: String // "idle" | "checking" | "up_to_date" | "available" | "installing" | "error"
    let message: String
    let releaseURL: String
    let zipURL: URL?
    let sha256URL: URL?

    func toPayload() -> [String: Any] {
        return [
            "currentVersion": currentVersion,
            "latestVersion": latestVersion,
            "updateAvailable": updateAvailable,
            "state": state,
            "message": message,
            "releaseURL": releaseURL
        ]
    }
}

final class AppUpdater {
    private static let latestReleaseAPI = URL(string: "https://api.github.com/repos/mmb-blue/break-guardian/releases/latest")!
    private static let fallbackReleasePage = "https://github.com/mmb-blue/break-guardian/releases/latest"
    private static let allowedDownloadHosts: Set<String> = [
        "github.com",
        "api.github.com",
        "objects.githubusercontent.com",
        "release-assets.githubusercontent.com"
    ]

    private let lock = NSLock()
    private(set) var status: AppUpdateStatus

    init() {
        let ver = Self.currentAppVersion()
        self.status = AppUpdateStatus(
            currentVersion: ver,
            latestVersion: ver,
            updateAvailable: false,
            state: "idle",
            message: "",
            releaseURL: Self.fallbackReleasePage,
            zipURL: nil,
            sha256URL: nil
        )
    }

    static func currentAppVersion() -> String {
        if let raw = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String {
            let clean = normalizeVersion(raw)
            if !clean.isEmpty { return clean }
        }
        return GuardianConfig.appVersion
    }

    static func normalizeVersion(_ raw: String) -> String {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        let withoutV = (trimmed.hasPrefix("v") || trimmed.hasPrefix("V")) ? String(trimmed.dropFirst()) : trimmed
        let clean = withoutV.split(separator: "-", maxSplits: 1).first.map(String.init) ?? withoutV
        let parts = clean.split(separator: ".")
        guard !parts.isEmpty, parts.allSatisfy({ Int($0) != nil }) else { return "" }
        return clean
    }

    static func isVersionNewer(_ candidate: String, than current: String) -> Bool {
        let a = normalizeVersion(candidate).split(separator: ".").compactMap { Int($0) }
        let b = normalizeVersion(current).split(separator: ".").compactMap { Int($0) }
        guard !a.isEmpty, !b.isEmpty else { return false }
        let count = max(a.count, b.count)
        for idx in 0..<count {
            let va = idx < a.count ? a[idx] : 0
            let vb = idx < b.count ? b[idx] : 0
            if va != vb { return va > vb }
        }
        return false
    }

    static func isTrustedGitHubURL(_ url: URL?) -> Bool {
        guard let url = url,
              url.scheme?.lowercased() == "https",
              let host = url.host?.lowercased() else {
            return false
        }
        return allowedDownloadHosts.contains(host)
    }

    static func parseExpectedSHA256(from sumsText: String, assetName: String) -> String? {
        for rawLine in sumsText.split(separator: "\n") {
            let line = rawLine.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !line.isEmpty else { continue }
            let parts = line.split(whereSeparator: { $0 == " " || $0 == "\t" })
            guard parts.count >= 2 else { continue }
            let hash = String(parts[0]).lowercased()
            let file = String(parts.last!).trimmingCharacters(in: CharacterSet(charactersIn: "*"))
            if (file == assetName || file.hasSuffix("/" + assetName)),
               hash.count == 64,
               hash.unicodeScalars.allSatisfy({ ($0.value >= 0x30 && $0.value <= 0x39) || ($0.value >= 0x61 && $0.value <= 0x66) }) {
                return hash
            }
        }
        return nil
    }

    static func computeSHA256Hex(of fileURL: URL) throws -> String {
        let data = try Data(contentsOf: fileURL)
        let digest = SHA256.hash(data: data)
        return digest.map { String(format: "%02x", $0) }.joined()
    }

    func checkForUpdates(silent: Bool, completion: @escaping (AppUpdateStatus) -> Void) {
        let cur = Self.currentAppVersion()
        if !silent {
            lock.lock()
            status = AppUpdateStatus(
                currentVersion: cur,
                latestVersion: status.latestVersion,
                updateAvailable: status.updateAvailable,
                state: "checking",
                message: "",
                releaseURL: status.releaseURL,
                zipURL: status.zipURL,
                sha256URL: status.sha256URL
            )
            let snap = status
            lock.unlock()
            DispatchQueue.main.async { completion(snap) }
        }

        var req = URLRequest(url: Self.latestReleaseAPI, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 8.0)
        req.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        req.setValue("BreakGuardian/\(cur)", forHTTPHeaderField: "User-Agent")

        URLSession.shared.dataTask(with: req) { [weak self] data, response, error in
            guard let self = self else { return }
            if let error = error {
                self.finishCheckWithError(silent: silent, current: cur, msg: error.localizedDescription, completion: completion)
                return
            }
            if let http = response as? HTTPURLResponse, http.statusCode != 200 {
                self.finishCheckWithError(silent: silent, current: cur, msg: "HTTP \(http.statusCode)", completion: completion)
                return
            }
            guard let data = data,
                  let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let tagName = json["tag_name"] as? String else {
                self.finishCheckWithError(silent: silent, current: cur, msg: "Invalid release metadata", completion: completion)
                return
            }

            let latest = Self.normalizeVersion(tagName)
            guard !latest.isEmpty else {
                self.finishCheckWithError(silent: silent, current: cur, msg: "Invalid version tag", completion: completion)
                return
            }

            let rawHTML = json["html_url"] as? String
            let pageURL = URL(string: rawHTML ?? "")
            let safePage = Self.isTrustedGitHubURL(pageURL) ? pageURL!.absoluteString : Self.fallbackReleasePage

            var zipURL: URL?
            var shaURL: URL?
            if let assets = json["assets"] as? [[String: Any]] {
                for asset in assets {
                    guard let name = asset["name"] as? String,
                          let dlStr = asset["browser_download_url"] as? String,
                          let dlURL = URL(string: dlStr),
                          Self.isTrustedGitHubURL(dlURL) else { continue }
                    if name == "BreakGuardian-macOS-universal.zip" {
                        zipURL = dlURL
                    } else if name == "SHA256SUMS.txt" {
                        shaURL = dlURL
                    }
                }
            }

            let hasUpdate = Self.isVersionNewer(latest, than: cur)
            let nextStatus = AppUpdateStatus(
                currentVersion: cur,
                latestVersion: latest,
                updateAvailable: hasUpdate,
                state: hasUpdate ? "available" : "up_to_date",
                message: "",
                releaseURL: safePage,
                zipURL: zipURL,
                sha256URL: shaURL
            )
            self.lock.lock()
            self.status = nextStatus
            self.lock.unlock()
            DispatchQueue.main.async { completion(nextStatus) }
        }.resume()
    }

    private func finishCheckWithError(silent: Bool, current: String, msg: String, completion: @escaping (AppUpdateStatus) -> Void) {
        lock.lock()
        if !silent {
            status = AppUpdateStatus(
                currentVersion: current,
                latestVersion: status.latestVersion,
                updateAvailable: status.updateAvailable,
                state: "error",
                message: msg,
                releaseURL: status.releaseURL,
                zipURL: status.zipURL,
                sha256URL: status.sha256URL
            )
        }
        let snap = status
        lock.unlock()
        DispatchQueue.main.async { completion(snap) }
    }

    func installAvailableUpdate(onProgress: @escaping (AppUpdateStatus) -> Void) {
        lock.lock()
        let curStatus = status
        guard curStatus.updateAvailable,
              let zipURL = curStatus.zipURL,
              let shaURL = curStatus.sha256URL,
              Self.isTrustedGitHubURL(zipURL),
              Self.isTrustedGitHubURL(shaURL) else {
            let releaseURL = URL(string: curStatus.releaseURL)
            lock.unlock()
            if let url = releaseURL, Self.isTrustedGitHubURL(url) {
                NSWorkspace.shared.open(url)
            }
            return
        }

        let bundleURL = Bundle.main.bundleURL.standardizedFileURL.resolvingSymlinksInPath()
        guard bundleURL.pathExtension == "app",
              !bundleURL.path.hasPrefix("/Volumes/"),
              bundleURL.path.contains("/Applications/") else {
            let releaseURL = URL(string: curStatus.releaseURL)
            status = AppUpdateStatus(
                currentVersion: curStatus.currentVersion,
                latestVersion: curStatus.latestVersion,
                updateAvailable: true,
                state: "error",
                message: "Open GitHub release to install into Applications",
                releaseURL: curStatus.releaseURL,
                zipURL: zipURL,
                sha256URL: shaURL
            )
            let snap = status
            lock.unlock()
            DispatchQueue.main.async { onProgress(snap) }
            if let url = releaseURL, Self.isTrustedGitHubURL(url) {
                NSWorkspace.shared.open(url)
            }
            return
        }

        status = AppUpdateStatus(
            currentVersion: curStatus.currentVersion,
            latestVersion: curStatus.latestVersion,
            updateAvailable: true,
            state: "installing",
            message: "",
            releaseURL: curStatus.releaseURL,
            zipURL: zipURL,
            sha256URL: shaURL
        )
        let installingSnap = status
        lock.unlock()
        DispatchQueue.main.async { onProgress(installingSnap) }

        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            guard let self = self else { return }
            do {
                let stageDir = FileManager.default.temporaryDirectory
                    .appendingPathComponent("BreakGuardianUpdate-\(UUID().uuidString)")
                try FileManager.default.createDirectory(at: stageDir, withIntermediateDirectories: true)

                let sumsData = try self.downloadSync(from: shaURL)
                guard let sumsText = String(data: sumsData, encoding: .utf8),
                      let expectedHash = Self.parseExpectedSHA256(from: sumsText, assetName: "BreakGuardian-macOS-universal.zip") else {
                    throw NSError(domain: "BreakGuardian", code: 2, userInfo: [NSLocalizedDescriptionKey: "Missing SHA-256 verification entry"])
                }

                let zipData = try self.downloadSync(from: zipURL)
                let zipFile = stageDir.appendingPathComponent("BreakGuardian-macOS-universal.zip")
                try zipData.write(to: zipFile, options: .atomic)

                let actualHash = try Self.computeSHA256Hex(of: zipFile)
                guard actualHash == expectedHash else {
                    try? FileManager.default.removeItem(at: stageDir)
                    throw NSError(domain: "BreakGuardian", code: 3, userInfo: [NSLocalizedDescriptionKey: "Checksum mismatch"])
                }

                let extractDir = stageDir.appendingPathComponent("extracted")
                try FileManager.default.createDirectory(at: extractDir, withIntermediateDirectories: true)
                let dittoStatus = try self.runTool("/usr/bin/ditto", args: ["-x", "-k", zipFile.path, extractDir.path])
                guard dittoStatus == 0 else {
                    try? FileManager.default.removeItem(at: stageDir)
                    throw NSError(domain: "BreakGuardian", code: 4, userInfo: [NSLocalizedDescriptionKey: "Archive extraction failed"])
                }

                let stagedApp = extractDir.appendingPathComponent("BreakGuardian.app")
                let stagedBin = stagedApp.appendingPathComponent("Contents/MacOS/BreakGuardian")
                guard FileManager.default.isExecutableFile(atPath: stagedBin.path) else {
                    try? FileManager.default.removeItem(at: stageDir)
                    throw NSError(domain: "BreakGuardian", code: 5, userInfo: [NSLocalizedDescriptionKey: "Invalid app bundle"])
                }

                _ = try? self.runTool("/usr/bin/xattr", args: ["-dr", "com.apple.quarantine", stagedApp.path])
                let verifyCode = try self.runTool("/usr/bin/codesign", args: ["--verify", "--deep", "--strict", stagedApp.path])
                let docCode = try self.runTool(stagedBin.path, args: ["--doctor"])
                guard verifyCode == 0, docCode == 0 else {
                    try? FileManager.default.removeItem(at: stageDir)
                    throw NSError(domain: "BreakGuardian", code: 6, userInfo: [NSLocalizedDescriptionKey: "Updated app verification failed"])
                }

                try self.spawnHelperAndRelaunch(stagedApp: stagedApp, currentApp: bundleURL, stageDir: stageDir)
                DispatchQueue.main.async {
                    NSApp.terminate(nil)
                }
            } catch {
                self.lock.lock()
                self.status = AppUpdateStatus(
                    currentVersion: curStatus.currentVersion,
                    latestVersion: curStatus.latestVersion,
                    updateAvailable: true,
                    state: "error",
                    message: error.localizedDescription,
                    releaseURL: curStatus.releaseURL,
                    zipURL: zipURL,
                    sha256URL: shaURL
                )
                let snap = self.status
                self.lock.unlock()
                DispatchQueue.main.async { onProgress(snap) }
            }
        }
    }

    private func downloadSync(from url: URL) throws -> Data {
        guard Self.isTrustedGitHubURL(url) else {
            throw NSError(domain: "BreakGuardian", code: 10, userInfo: [NSLocalizedDescriptionKey: "Untrusted update host"])
        }
        var req = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 25.0)
        req.setValue("BreakGuardian/\(Self.currentAppVersion())", forHTTPHeaderField: "User-Agent")

        let sem = DispatchSemaphore(value: 0)
        var outData: Data?
        var outErr: Error?
        var httpCode: Int = 0
        URLSession.shared.dataTask(with: req) { data, resp, err in
            outData = data
            outErr = err
            httpCode = (resp as? HTTPURLResponse)?.statusCode ?? 0
            sem.signal()
        }.resume()
        if sem.wait(timeout: .now() + 26.0) == .timedOut {
            throw NSError(domain: "BreakGuardian", code: 11, userInfo: [NSLocalizedDescriptionKey: "Download timed out"])
        }
        if let err = outErr { throw err }
        guard httpCode == 200, let data = outData else {
            throw NSError(domain: "BreakGuardian", code: 12, userInfo: [NSLocalizedDescriptionKey: "Download failed (HTTP \(httpCode))"])
        }
        return data
    }

    private func runTool(_ path: String, args: [String]) throws -> Int32 {
        let proc = Process()
        proc.executableURL = URL(fileURLWithPath: path)
        proc.arguments = args
        proc.standardOutput = Pipe()
        proc.standardError = Pipe()
        try proc.run()
        proc.waitUntilExit()
        return proc.terminationStatus
    }

    private func spawnHelperAndRelaunch(stagedApp: URL, currentApp: URL, stageDir: URL) throws {
        let pid = ProcessInfo.processInfo.processIdentifier
        let userApps = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Applications/BreakGuardian.app").path
        let script = """
        OLD_PID="$1"
        STAGED="$2"
        TARGET="$3"
        FALLBACK="$4"
        STAGE_DIR="$5"
        i=0
        while kill -0 "$OLD_PID" 2>/dev/null && [ "$i" -lt 40 ]; do
          sleep 0.25
          i=$((i + 1))
        done
        FINAL_TARGET="$TARGET"
        BACKUP="${TARGET}.bgbak.$$"
        if mv "$TARGET" "$BACKUP" 2>/dev/null; then
          if /usr/bin/ditto "$STAGED" "$TARGET" 2>/dev/null; then
            rm -rf "$BACKUP"
          else
            mv "$BACKUP" "$TARGET" 2>/dev/null || true
            mkdir -p "$(dirname "$FALLBACK")"
            rm -rf "$FALLBACK"
            /usr/bin/ditto "$STAGED" "$FALLBACK"
            FINAL_TARGET="$FALLBACK"
          fi
        else
          mkdir -p "$(dirname "$FALLBACK")"
          rm -rf "$FALLBACK"
          /usr/bin/ditto "$STAGED" "$FALLBACK"
          FINAL_TARGET="$FALLBACK"
        fi
        /usr/bin/xattr -dr com.apple.quarantine "$FINAL_TARGET" 2>/dev/null || true
        rm -rf "$STAGE_DIR"
        /usr/bin/open -n "$FINAL_TARGET"
        """
        let helper = Process()
        helper.executableURL = URL(fileURLWithPath: "/bin/sh")
        helper.arguments = ["-c", script, "bg_updater", String(pid), stagedApp.path, currentApp.path, userApps, stageDir.path]
        helper.standardOutput = Pipe()
        helper.standardError = Pipe()
        try helper.run()
    }
}
