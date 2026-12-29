import CryptoKit
import FanCore
import Foundation

/// Finds newer GitHub releases and installs them with the release's own scripts/install.sh.
@MainActor
final class Updater: ObservableObject {
    enum State: Equatable { case idle, checking, latest, available(String), installing, failed }
    struct Release: Decodable {
        struct Asset: Decodable { let name: String, digest: String?, browser_download_url: URL }
        let tag_name: String, assets: [Asset]
    }
    struct Failure: Error, CustomStringConvertible { let description: String }

    @Published private(set) var state = State.idle
    let current = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0.0.0"
    private var release: Release?
    private var timer: Timer?
    private static let latest = URL(string: "https://api.github.com/repos/jshsakura/oc-fancurve/releases/latest")!

    func start() {
        Task { await check() }
        timer = Timer.scheduledTimer(withTimeInterval: 24 * 3600, repeats: true) { [weak self] _ in
            Task { @MainActor in await self?.check() }
        }
    }

    func check() async {
        guard state != .installing, state != .checking else { return }
        state = .checking
        do {
            let r = try JSONDecoder().decode(Release.self, from: try await Self.get(Self.latest))
            guard let new = Version(r.tag_name), let old = Version(current) else { throw Failure(description: "version") }
            release = r
            state = new > old ? .available(new.description) : .latest
        } catch {
            NSLog("update check: \(error)")
            state = .failed
        }
    }

    func install() async {
        guard let release, state != .installing else { return }
        state = .installing
        do {
            try await Self.install(release)
        } catch {
            NSLog("update: \(error)")
            state = .failed
        }
    }

    nonisolated private static func get(_ url: URL) async throws -> Data {
        var r = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 60)
        r.setValue("oc-fancurve", forHTTPHeaderField: "User-Agent")
        let (data, response) = try await URLSession.shared.data(for: r)
        let code = (response as? HTTPURLResponse)?.statusCode ?? 0
        guard code == 200 else { throw Failure(description: "HTTP \(code) \(url.lastPathComponent)") }
        return data
    }

    nonisolated private static func install(_ r: Release) async throws {
        guard let asset = r.assets.first(where: { $0.name == "oc-fancurve-\(r.tag_name).zip" }), let digest = asset.digest else {
            throw Failure(description: "release has no package")
        }
        let zip = try await get(asset.browser_download_url)
        let hash = "sha256:" + SHA256.hash(data: zip).map { String(format: "%02x", $0) }.joined()
        guard hash == digest else { throw Failure(description: "checksum mismatch") }

        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("oc-fancurve-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        let file = dir.appendingPathComponent("update.zip")
        try zip.write(to: file)
        let log = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Logs/oc-fancurve-update.log")
        let script = #"cd "$1" && ditto -x -k update.zip . && bash oc-fancurve/scripts/install.sh; s=$?; rm -rf "$1"; exit $s"#
        let status = try await Task.detached { try runDetached(["/bin/bash", "-c", script, "update", dir.path], log: log.path) }.value
        // On success the installer has already replaced and restarted this app.
        guard status == 0 else { throw Failure(description: "installer status \(status), see \(log.path)") }
    }

    /// In its own session, so launchd doesn't kill the installer together with the app it is replacing.
    nonisolated private static func runDetached(_ args: [String], log: String) throws -> Int32 {
        var attr: posix_spawnattr_t?, files: posix_spawn_file_actions_t?, pid: pid_t = 0, status: Int32 = 0
        posix_spawnattr_init(&attr)
        posix_spawn_file_actions_init(&files)
        defer { posix_spawnattr_destroy(&attr); posix_spawn_file_actions_destroy(&files) }
        posix_spawnattr_setflags(&attr, Int16(POSIX_SPAWN_SETSID))
        posix_spawn_file_actions_addopen(&files, 0, "/dev/null", O_RDONLY, 0)
        posix_spawn_file_actions_addopen(&files, 1, log, O_WRONLY | O_CREAT | O_TRUNC, 0o600)
        posix_spawn_file_actions_adddup2(&files, 1, 2)
        var argv = args.map { strdup($0) } + [nil]
        defer { argv.forEach { free($0) } }
        let e = posix_spawn(&pid, args[0], &files, &attr, &argv, environ)
        guard e == 0 else { throw Failure(description: "spawn \(e)") }
        while waitpid(pid, &status, 0) < 0 { if errno != EINTR { throw Failure(description: "wait \(errno)") } }
        return status
    }
}
