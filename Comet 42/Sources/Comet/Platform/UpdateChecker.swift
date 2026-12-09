import Foundation
import Observation

/// Asks GitHub once a day whether a newer release exists, and installs it when the reader asks.
/// The download is checked against the running app's own signature before it replaces anything
/// (see `UpdateInstaller`).
@Observable
final class UpdateChecker {
    enum State: Equatable {
        case idle
        case checking
        case upToDate
        case available(UpdateInstaller.Release)
        case downloading(version: String, progress: Double)
        case installing(version: String)
        /// `page` is where to get the update by hand, when installing it here failed.
        case failed(String, page: URL?)
    }

    private(set) var state = State.idle
    private(set) var lastChecked: Date?
    @ObservationIgnored private var timer: Timer?
    @ObservationIgnored private var installTask: Task<Void, Never>?

    nonisolated static let latestRelease = URL(
        string: "https://api.github.com/repos/16th-psyche/Comet-42/releases/latest")!
    nonisolated static let releasesPage = URL(string: "https://github.com/16th-psyche/Comet-42/releases")!

    /// Nil when running outside an app bundle, where there is no version to compare.
    var currentVersion: String? {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String
    }

    /// The release on offer, while there is one.
    var availableRelease: UpdateInstaller.Release? {
        if case .available(let release) = state { return release }
        return nil
    }

    var isBusy: Bool {
        switch state {
        case .checking, .downloading, .installing: true
        default: false
        }
    }

    func start() {
        Task { await check() }
        guard timer == nil else { return }
        let timer = Timer(timeInterval: 24 * 60 * 60, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self else { return }
                Task { await self.check() }
            }
        }
        timer.tolerance = 60 * 60
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    func stop() {
        timer?.invalidate()
        timer = nil
    }

    func check() async {
        guard !isBusy, let current = currentVersion else { return }
        state = .checking
        do {
            let release = try await Self.fetchLatest(userAgent: "Comet-42/\(current)")
            state = Self.isVersion(release.version, newerThan: current) ? .available(release) : .upToDate
            lastChecked = Date()
        } catch let failure as UpdateInstaller.Failure {
            state = .failed(failure.message, page: nil)
        } catch {
            state = .failed("Couldn’t reach GitHub.", page: nil)
        }
    }

    /// Downloads the offered release, checks it, replaces this app and relaunches.
    func install() {
        guard let release = availableRelease else { return }
        state = .downloading(version: release.version, progress: 0)
        installTask = Task {
            do {
                let target = try UpdateInstaller.installedBundle()
                let requirement = try UpdateInstaller.ownRequirement()
                let installed = try await UpdateInstaller.install(
                    release, replacing: target, requirement: requirement
                ) { fraction in
                    Task { @MainActor [weak self] in
                        guard let self, case .downloading = self.state else { return }
                        // The last few percent are the checks, so the bar never sits at 100%.
                        self.state = .downloading(version: release.version, progress: fraction * 0.95)
                    }
                }
                state = .installing(version: release.version)
                try? await Task.sleep(for: .milliseconds(400))
                UpdateInstaller.relaunch(installed)
            } catch is CancellationError {
                state = .available(release)
            } catch let failure as UpdateInstaller.Failure {
                state = .failed(failure.message, page: release.page)
            } catch {
                state = Task.isCancelled
                    ? .available(release)
                    : .failed("The update couldn’t be installed: \(error.localizedDescription)", page: release.page)
            }
        }
    }

    func cancelInstall() {
        installTask?.cancel()
        installTask = nil
    }

    /// The latest release and the files the updater needs from it.
    nonisolated static func fetchLatest(userAgent: String) async throws -> UpdateInstaller.Release {
        // Private, cache-less session: the answer is never written to disk.
        let configuration = URLSessionConfiguration.ephemeral
        configuration.urlCache = nil
        configuration.timeoutIntervalForRequest = 15
        let session = URLSession(configuration: configuration)
        defer { session.finishTasksAndInvalidate() }
        var request = URLRequest(url: latestRelease)
        request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        request.setValue(userAgent, forHTTPHeaderField: "User-Agent")
        let (data, response) = try await session.data(for: request)
        guard (response as? HTTPURLResponse)?.statusCode == 200,
            let object = try JSONSerialization.jsonObject(with: data) as? [String: Any],
            let tag = object["tag_name"] as? String
        else { throw UpdateInstaller.Failure("GitHub didn’t return a release.") }
        let version = tag.hasPrefix("v") ? String(tag.dropFirst()) : tag
        let page = (object["html_url"] as? String).flatMap(URL.init(string:)) ?? releasesPage
        let assets = (object["assets"] as? [[String: Any]] ?? []).compactMap { asset -> (String, URL)? in
            guard let name = asset["name"] as? String,
                let link = (asset["browser_download_url"] as? String).flatMap(URL.init(string:))
            else { return nil }
            return (name, link)
        }
        guard let archive = assets.first(where: { $0.0.hasSuffix(".zip") }),
            let sums = assets.first(where: { $0.0 == "SHA256SUMS.txt" })
        else { throw UpdateInstaller.Failure("The latest release has no app to download.") }
        return UpdateInstaller.Release(
            version: version, page: page, archive: archive.1, archiveName: archive.0, checksums: sums.1)
    }

    /// Numeric, part by part, so 1.10.0 is newer than 1.9.2.
    nonisolated static func isVersion(_ candidate: String, newerThan current: String) -> Bool {
        let a = candidate.split(separator: ".").map { Int($0) ?? 0 }
        let b = current.split(separator: ".").map { Int($0) ?? 0 }
        for index in 0..<max(a.count, b.count) {
            let x = index < a.count ? a[index] : 0
            let y = index < b.count ? b[index] : 0
            if x != y { return x > y }
        }
        return false
    }
}
