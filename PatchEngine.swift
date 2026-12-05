import Foundation

enum PatchEngine {
    // Successful codecs may return a warning. A thrown error always discards the staged file.
    static func run(create: Bool, format: PatchFormat, first: URL, second: URL,
                    destination: URL, ignoreChecksum: Bool = false) throws -> String {
        var a = stat(), b = stat()
        guard stat(first.path, &a) == 0, stat(second.path, &b) == 0,
              a.st_mode & S_IFMT == S_IFREG, b.st_mode & S_IFMT == S_IFREG else {
            throw PatchError("Choose two readable input files and a destination.")
        }
        try validateOutput(destination, first: a, second: b)
        let actual = create ? format : PatchFormat.identify(first)
        let fm = FileManager.default
        let folder = destination.deletingLastPathComponent().appendingPathComponent(UUID().uuidString)
        try fm.createDirectory(at: folder, withIntermediateDirectories: false, attributes: [.posixPermissions: 0o700])
        defer { try? fm.removeItem(at: folder) }
        let stage = folder.appendingPathComponent("output")
        let warning = try process(create: create, format: actual, first: first, second: second,
                                  output: stage, ignoreChecksum: ignoreChecksum)
        guard rename(stage.path, destination.path) == 0 else { throw PatchError("Could not save the completed file.") }
        return warning
    }

    private static func makeWorkingCopy(of input: URL, at output: URL) throws {
        // These two codecs edit their input in place. Copy the file behind any
        // symbolic link so they can only modify a private, writable file.
        try FileManager.default.copyItem(at: input.resolvingSymlinksInPath(), to: output)
        try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: output.path)
    }

    private static func process(create: Bool, format: PatchFormat, first: URL, second: URL,
                                output: URL, ignoreChecksum: Bool) throws -> String {
        let a = first.path, b = second.path, out = output.path
        switch format {
        case .bps, .bpsDelta, .ips, .ups:
            let operation: MPFlipsOperation
            if !create { operation = MPFlipsApply }
            else {
                switch format {
                case .ips: operation = MPFlipsCreateIPS
                case .bps: operation = MPFlipsCreateLinear
                case .bpsDelta: operation = MPFlipsCreateDelta
                default: throw PatchError("UPS patch creation is unavailable.")
                }
            }
            let result = MPFlipsRun(operation, a, b, out)
            if result.status == MPFlipsSuccess { return "" }
            let message = result.description.map { String(cString: $0) } ?? "Unknown codec error."
            if result.status == MPFlipsWarning { return "Warning: " + message }
            throw PatchError("Failed to " + (create ? "create " : "apply ") + format.name + " patch: " + message)
        case .ppf:
            if !create { try makeWorkingCopy(of: second, at: output) }
            let status = create ? makePPF(a, b, out) : applyPPF(out, a)
            switch status {
            case 0: break
            case PPFERROR_WRONG_INPUT_SIZE: throw PatchError("The file size does not match the PPF requirements.")
            case PPFERROR_PATCH_VALIDATION_FAILED: throw PatchError("The PPF patch failed validation.")
            case PPFERROR_VERSION_UNSUPPORTED: throw PatchError("Unsupported PPF version.")
            default: throw PatchError("PPF operation failed (\(status)).  Check the inputs and available disk space.")
            }
        case .rup:
            guard !create else { throw PatchError("Ninja patch creation is unavailable.") }
            try makeWorkingCopy(of: second, at: output)
            switch rup2_apply(a, out) {
            case 0: break
            case RUP_MD5_MISMATCH: throw PatchError("The original file does not match the Ninja patch checksum.")
            case RUP_WRONG_FORMAT: throw PatchError("Choose a Ninja 2 patch.")
            case RUP_BAD_PATCH: throw PatchError("Invalid Ninja patch data.")
            default: throw PatchError("Could not read the patch or write the Ninja result.")
            }
        case .bsdiff:
            let status = create ? bsdiff_perform(a, b, out) : bspatch_perform(b, out, a)
            switch status {
            case 0: break
            case 2: throw PatchError("The BSDiff patch appears to be corrupt.")
            case 5: throw PatchError("There is insufficient memory to create the BSDiff patch.")
            default: throw PatchError("BSDiff could not read the inputs or write the result.")
            }
        case .xdelta:
            guard let source = fopen(create ? a : b, "rb") else { throw PatchError("Cannot read the original file.") }
            defer { fclose(source) }
            guard let data = fopen(create ? b : a, "rb") else { throw PatchError("Cannot read the patch input.") }
            defer { fclose(data) }
            guard let target = fopen(out, "wb") else { throw PatchError("Cannot create the output file.") }
            let ignore = !create && ignoreChecksum
            let status = MPXDeltaStream(create, data, source, target, ignore)
            guard fclose(target) == 0, status == 0 else { throw PatchError("XDelta failed.  Check the files and available disk space.") }
            if ignore { return "The patch was applied with checksum verification disabled." }
        case .unknown: throw PatchError("Unsupported patch format.")
        }
        return ""
    }
}
