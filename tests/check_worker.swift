import Foundation

@main
struct WorkerCheck {
    @MainActor
    static func main() async throws {
        let folder = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
        let a = folder.appendingPathComponent("original"), b = folder.appendingPathComponent("modified")
        let patch = folder.appendingPathComponent("patch"), result = folder.appendingPathComponent("result")
        let modified = Data("modified".utf8)
        try Data("original".utf8).write(to: a)
        try modified.write(to: b)
        for (create, first, second, destination) in [(true, a, b, patch), (false, patch, a, result)] {
            let job = PatchJob()
            let timeout = Task {
                try await Task.sleep(nanoseconds: 30_000_000_000)
                job.cancel()
            }
            defer { timeout.cancel() }
            try await withCheckedThrowingContinuation { (reply: CheckedContinuation<Void, Error>) in
                job.start(create: create, format: .bpsDelta, first: first, second: second, destination: destination,
                          ignoreChecksum: false) { ok, message in
                    if ok { reply.resume() } else { reply.resume(throwing: PatchError(message)) }
                }
            }
        }
        guard try Data(contentsOf: result) == modified else { throw PatchError("Patch output differs.") }
    }
}
