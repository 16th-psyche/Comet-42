import AppKit
import CryptoKit
import Foundation
import Security

/// Downloads a release, proves it is ours, and puts it in place of the running app.
///
/// Trust comes from the code signature, not from where the file was downloaded: the new
/// bundle must satisfy the running app's own designated requirement (same bundle id, same signing
/// certificate). Releases are signed with the same certificate as every earlier build, so a
/// genuine update passes and anything else is refused, whatever GitHub served. The checksum from
/// the release's SHA256SUMS.txt catches a damaged download before the signature is checked.
nonisolated enum UpdateInstaller {
    struct Failure: LocalizedError {
        let message: String
        var errorDescription: String? { message }
        init(_ message: String) { self.message = message }
    }

    /// The release files the updater needs, from GitHub's latest-release answer.
    struct Release: Equatable, Sendable {
        let version: String
        let page: URL
        let archive: URL
        let archiveName: String
        let checksums: URL
    }

    /// The bundle to replace, or why this copy can't update itself.
    static func installedBundle() throws -> URL {
        let bundle = Bundle.main.bundleURL
        guard bundle.pathExtension == "app" else {
            throw Failure("Comet 42 isn’t running from an app bundle, so it can’t update itself.")
        }
        if bundle.path.contains("/AppTranslocation/") {
            throw Failure("Move Comet 42 to your Applications folder, open it from there, then update.")
        }
        let parent = bundle.deletingLastPathComponent()
        guard FileManager.default.isWritableFile(atPath: parent.path) else {
            throw Failure("Comet 42 can’t write to \(parent.path). Download the update from GitHub instead.")
        }
        return bundle
    }

    /// The running app's designated requirement. An ad hoc build has none worth trusting.
    static func ownRequirement() throws -> SecRequirement {
        var code: SecCode?
        var staticCode: SecStaticCode?
        var requirement: SecRequirement?
        guard SecCodeCopySelf([], &code) == errSecSuccess, let code,
            SecCodeCopyStaticCode(code, [], &staticCode) == errSecSuccess, let staticCode,
            SecCodeCopyDesignatedRequirement(staticCode, [], &requirement) == errSecSuccess,
            let requirement
        else {
            throw Failure("This copy of Comet 42 isn’t signed, so it can’t check an update. Download it from GitHub instead.")
        }
        return requirement
    }

    /// The designated requirement of the app at `url`, for the self-test.
    static func requirement(ofAppAt url: URL) throws -> SecRequirement {
        var staticCode: SecStaticCode?
        var requirement: SecRequirement?
        guard SecStaticCodeCreateWithPath(url as CFURL, [], &staticCode) == errSecSuccess, let staticCode,
            SecCodeCopyDesignatedRequirement(staticCode, [], &requirement) == errSecSuccess,
            let requirement
        else { throw Failure("Couldn’t read the signature of \(url.lastPathComponent).") }
        return requirement
    }

    /// Download, verify and swap in the new version. Returns the installed bundle's URL.
    static func install(
        _ release: Release, replacing target: URL, requirement: SecRequirement,
        progress: @escaping @Sendable (Double) -> Void
    ) async throws -> URL {
        let fileManager = FileManager.default
        // On the target's volume, so the final swap is a rename rather than a copy.
        let work = try fileManager.url(
            for: .itemReplacementDirectory, in: .userDomainMask, appropriateFor: target, create: true)
        defer { try? fileManager.removeItem(at: work) }

        let archive = work.appending(path: release.archiveName)
        try await download(release.archive, to: archive, progress: progress)
        try Task.checkCancellation()

        let sums = try await text(at: release.checksums)
        guard let expected = checksum(for: release.archiveName, in: sums) else {
            throw Failure("The release doesn’t list a checksum for \(release.archiveName).")
        }
        guard try sha256(of: archive) == expected else {
            throw Failure("The download was damaged (its checksum doesn’t match). Try again.")
        }

        let unpacked = work.appending(path: "unpacked")
        try run("/usr/bin/ditto", ["-x", "-k", archive.path, unpacked.path])
        guard
            let app = try fileManager.contentsOfDirectory(at: unpacked, includingPropertiesForKeys: nil)
                .first(where: { $0.pathExtension == "app" })
        else { throw Failure("The download doesn’t contain an app.") }

        try verify(app, requirement: requirement, version: release.version)
        try Task.checkCancellation()
        // Downloaded by the app itself, so not quarantined; cleared anyway so a relaunch never
        // stops at Gatekeeper for a bundle whose signature was just checked.
        try? run("/usr/bin/xattr", ["-dr", "com.apple.quarantine", app.path])

        guard let installed = try fileManager.replaceItemAt(target, withItemAt: app) else {
            throw Failure("Couldn’t replace \(target.lastPathComponent).")
        }
        return installed
    }

    /// The signature, bundle id and version, so only our own build of the expected version goes in.
    static func verify(_ app: URL, requirement: SecRequirement, version: String) throws {
        var staticCode: SecStaticCode?
        guard SecStaticCodeCreateWithPath(app as CFURL, [], &staticCode) == errSecSuccess, let staticCode
        else { throw Failure("Couldn’t read the update’s signature.") }
        let flags = SecCSFlags(
            rawValue: kSecCSCheckAllArchitectures | kSecCSStrictValidate | kSecCSCheckNestedCode)
        guard SecStaticCodeCheckValidity(staticCode, flags, requirement) == errSecSuccess else {
            throw Failure("The update isn’t signed by the Comet 42 developer, so it wasn’t installed.")
        }
        let info = Bundle(url: app)?.infoDictionary ?? [:]
        guard info["CFBundleIdentifier"] as? String == Bundle.main.bundleIdentifier
            || Bundle.main.bundleIdentifier == nil
        else { throw Failure("The update is a different app, so it wasn’t installed.") }
        guard info["CFBundleShortVersionString"] as? String == version else {
            throw Failure("The download is not version \(version), so it wasn’t installed.")
        }
    }

    /// Opens the new copy once this process has gone, then quits.
    @MainActor
    static func relaunch(_ app: URL) {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/bin/sh")
        process.arguments = [
            "-c", "while /bin/kill -0 \"$0\" 2>/dev/null; do /bin/sleep 0.2; done; /usr/bin/open \"$1\"",
            String(ProcessInfo.processInfo.processIdentifier), app.path
        ]
        try? process.run()
        NSApp.terminate(nil)
    }

    // MARK: - Pieces

    static func checksum(for name: String, in sums: String) -> String? {
        for line in sums.split(whereSeparator: \.isNewline) {
            let parts = line.split(separator: " ", omittingEmptySubsequences: true)
            guard parts.count >= 2 else { continue }
            let file = parts.last.map { $0.hasPrefix("*") ? String($0.dropFirst()) : String($0) }
            if file == name { return parts[0].lowercased() }
        }
        return nil
    }

    static func sha256(of file: URL) throws -> String {
        let handle = try FileHandle(forReadingFrom: file)
        defer { try? handle.close() }
        var hasher = SHA256()
        while let chunk = try handle.read(upToCount: 1 << 20), !chunk.isEmpty {
            hasher.update(data: chunk)
        }
        return hasher.finalize().map { String(format: "%02x", $0) }.joined()
    }

    private static func session() -> URLSession {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.urlCache = nil
        configuration.timeoutIntervalForRequest = 30
        return URLSession(configuration: configuration)
    }

    private static func text(at url: URL) async throws -> String {
        let session = session()
        defer { session.finishTasksAndInvalidate() }
        let (data, response) = try await session.data(from: url)
        guard (response as? HTTPURLResponse)?.statusCode == 200 else {
            throw Failure("Couldn’t download the release’s checksums.")
        }
        return String(decoding: data, as: UTF8.self)
    }

    private static func download(
        _ url: URL, to destination: URL, progress: @escaping @Sendable (Double) -> Void
    ) async throws {
        let session = session()
        defer { session.finishTasksAndInvalidate() }
        let (bytes, response) = try await session.bytes(from: url)
        guard (response as? HTTPURLResponse)?.statusCode == 200 else {
            throw Failure("Couldn’t download the update from GitHub.")
        }
        let expected = response.expectedContentLength
        FileManager.default.createFile(atPath: destination.path, contents: nil)
        let handle = try FileHandle(forWritingTo: destination)
        defer { try? handle.close() }
        var buffer = Data()
        buffer.reserveCapacity(1 << 18)
        var written: Int64 = 0
        var reported = -1
        for try await byte in bytes {
            buffer.append(byte)
            guard buffer.count >= 1 << 18 else { continue }
            try handle.write(contentsOf: buffer)
            written += Int64(buffer.count)
            buffer.removeAll(keepingCapacity: true)
            try Task.checkCancellation()
            if expected > 0 {
                let percent = Int(Double(written) / Double(expected) * 100)
                if percent != reported {
                    reported = percent
                    progress(Double(written) / Double(expected))
                }
            }
        }
        try handle.write(contentsOf: buffer)
        progress(1)
    }

    private static func run(_ tool: String, _ arguments: [String]) throws {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: tool)
        process.arguments = arguments
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        try process.run()
        process.waitUntilExit()
        guard process.terminationStatus == 0 else {
            throw Failure("Couldn’t unpack the update.")
        }
    }
}
