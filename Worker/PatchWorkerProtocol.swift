import Foundation

// NSXPCInterface uses the Objective-C runtime to describe the wire protocol.
@objc(MPWorkerProtocol)
protocol PatchWorkerProtocol {
    func run(_ first: FileHandle, second: FileHandle, output: FileHandle,
             firstExtension: String, secondExtension: String, create: Bool, format: Int,
             ignoreChecksum: Bool, reply: @escaping (Bool, String) -> Void)
}

let patchServiceIdentifier = "com.koralatov.MultiPatch.Worker"
