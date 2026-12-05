import Foundation

enum Operation: String {
    case apply = "--apply"
    case create = "--create"
}

func report(_ message: String) {
    FileHandle.standardError.write(Data((message + "\n").utf8))
}

let arguments = CommandLine.arguments
guard arguments.count == 5, let operation = Operation(rawValue: arguments[1]) else {
    report("""
        Usage: cmdMultiPatch --apply patch original output
               cmdMultiPatch --create original modified patch
        """)
    exit(EXIT_FAILURE)
}

let destination = URL(fileURLWithPath: arguments[4])
do {
    let warning = try PatchEngine.run(create: operation == .create, format: .encoder(for: destination.pathExtension),
                                      first: URL(fileURLWithPath: arguments[2]), second: URL(fileURLWithPath: arguments[3]),
                                      destination: destination)
    if !warning.isEmpty { report(warning) }
    print(operation == .create ? "Patch created!" : "Done patching!")
} catch {
    report(error.localizedDescription)
    exit(EXIT_FAILURE)
}
