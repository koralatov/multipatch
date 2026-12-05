import Foundation

@MainActor
final class PatchJob {
    private var connection: NSXPCConnection?
    private var directory: URL?
    private var output: FileHandle?
    private var completion: ((Bool, String) -> Void)?

    func cancel() { finish(false, "Cancelled.") }

    private func finish(_ success: Bool, _ message: String) {
        guard let callback = completion else { return }
        completion = nil
        connection?.invalidate()
        connection = nil
        try? output?.close()
        output = nil
        if let directory { try? FileManager.default.removeItem(at: directory) }
        callback(success, message)
    }

    func start(create: Bool, format: PatchFormat, first: URL, second: URL, destination: URL,
               ignoreChecksum: Bool, completion: @escaping (Bool, String) -> Void) {
        self.completion = completion
        do {
            let a = try FileHandle(forReadingFrom: first), b = try FileHandle(forReadingFrom: second)
            var one = stat(), two = stat()
            guard fstat(a.fileDescriptor, &one) == 0, fstat(b.fileDescriptor, &two) == 0,
                  one.st_mode & S_IFMT == S_IFREG, two.st_mode & S_IFMT == S_IFREG else {
                throw PatchError("Choose two regular input files.")
            }
            try validateOutput(destination, first: one, second: two)
            let folder = try FileManager.default.url(for: .itemReplacementDirectory, in: .userDomainMask,
                                                     appropriateFor: destination, create: true)
            directory = folder
            let stage = folder.appendingPathComponent("result")
            let fd = open(stage.path, O_RDWR | O_CREAT | O_EXCL, 0o600)
            guard fd >= 0 else { throw PatchError("Cannot prepare the destination.") }
            let handle = FileHandle(fileDescriptor: fd, closeOnDealloc: true)
            output = handle
            let client = NSXPCConnection(serviceName: patchServiceIdentifier)
            connection = client
            client.remoteObjectInterface = NSXPCInterface(with: PatchWorkerProtocol.self)
            let reply: (Bool, String) -> Void = { success, message in
                Task { @MainActor in
                    guard self.completion != nil else { return }
                    if success && (fsync(fd) != 0 || rename(stage.path, destination.path) != 0) {
                        self.finish(false, "The completed file could not be saved.")
                    } else {
                        self.finish(success, message)
                    }
                }
            }
            client.interruptionHandler = { reply(false, "The patch worker stopped before finishing.") }
            client.invalidationHandler = { reply(false, "The patch worker disconnected.") }
            client.resume()
            guard let worker = client.remoteObjectProxyWithErrorHandler({ reply(false, $0.localizedDescription) })
                                    as? PatchWorkerProtocol else { throw PatchError("Cannot contact the patch worker.") }
            worker.run(a, second: b, output: handle, firstExtension: first.pathExtension, secondExtension: second.pathExtension,
                       create: create, format: format.rawValue, ignoreChecksum: ignoreChecksum, reply: reply)
        } catch { finish(false, error.localizedDescription) }
    }
}
