import Foundation

final class WorkerJob: NSObject, PatchWorkerProtocol {
    private static let codecs = NSLock()
    private let state = NSLock()
    private var cancelled = false

    func cancel() {
        state.lock()
        cancelled = true
        state.unlock()
    }

    private func checkCancellation() throws {
        state.lock()
        defer { state.unlock() }
        if cancelled { throw CancellationError() }
    }

    private func materialise(_ handle: FileHandle, in folder: URL, name: String, suffix: String) throws -> URL {
        var url = folder.appendingPathComponent(name)
        if ["smc", "sfc"].contains(suffix.lowercased()) { url.appendPathExtension(suffix.lowercased()) }
        if fclonefileat(handle.fileDescriptor, AT_FDCWD, url.path, 0) == 0 { return url }
        let fd = open(url.path, O_WRONLY | O_CREAT | O_EXCL, 0o600)
        guard fd >= 0 else { throw PatchError("Could not prepare the patch files.") }
        let copied = fcopyfile(handle.fileDescriptor, fd, nil, copyfile_flags_t(COPYFILE_DATA))
        guard close(fd) == 0, copied == 0 else { throw PatchError("Could not copy the patch inputs.") }
        return url
    }

    func run(_ first: FileHandle, second: FileHandle, output: FileHandle,
             firstExtension: String, secondExtension: String, create: Bool, format: Int,
             ignoreChecksum: Bool, reply: @escaping (Bool, String) -> Void) {
        do {
            let fm = FileManager.default
            let folder = fm.temporaryDirectory.appendingPathComponent(UUID().uuidString)
            try fm.createDirectory(at: folder, withIntermediateDirectories: false, attributes: [.posixPermissions: 0o700])
            defer { try? fm.removeItem(at: folder) }
            let a = try materialise(first, in: folder, name: "first", suffix: firstExtension)
            let b = try materialise(second, in: folder, name: "second", suffix: secondExtension)
            let result = folder.appendingPathComponent("result")
            // Some of the native codecs retain process-wide state.
            let warning: String
            do {
                Self.codecs.lock()
                defer { Self.codecs.unlock() }
                try checkCancellation()
                warning = try PatchEngine.run(create: create, format: PatchFormat(rawValue: format) ?? .unknown,
                                              first: a, second: b, destination: result, ignoreChecksum: ignoreChecksum)
            }
            try checkCancellation()
            let file = try FileHandle(forReadingFrom: result)
            defer { try? file.close() }
            guard fcopyfile(file.fileDescriptor, output.fileDescriptor, nil, copyfile_flags_t(COPYFILE_DATA)) == 0 else {
                throw PatchError("Could not write the completed output.")
            }
            reply(true, warning)
        } catch { reply(false, error.localizedDescription) }
    }
}

final class WorkerListener: NSObject, NSXPCListenerDelegate {
    func listener(_ listener: NSXPCListener, shouldAcceptNewConnection connection: NSXPCConnection) -> Bool {
        let job = WorkerJob()
        connection.exportedInterface = NSXPCInterface(with: PatchWorkerProtocol.self)
        connection.exportedObject = job
        connection.invalidationHandler = { job.cancel() }
        connection.resume()
        return true
    }
}

let delegate = WorkerListener()
let listener = NSXPCListener.service()
listener.delegate = delegate
withExtendedLifetime(delegate) { listener.resume() }
