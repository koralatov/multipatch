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

let destination = arguments[4]
if let result = MPRunPatch(operation == .create, MPOutputFormat(destination),
                           arguments[2], arguments[3], destination) {
    report(result.message)
    if !result.isWarning { exit(EXIT_FAILURE) }
}
print(operation == .create ? "Patch created!" : "Done patching!")
