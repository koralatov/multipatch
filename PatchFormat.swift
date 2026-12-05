import Foundation

enum PatchFormat: Int {
    case unknown, ups, xdelta, ips, ppf, bsdiff, bps, bpsDelta, rup

    var name: String {
        switch self {
        case .unknown: return ""
        case .bps, .bpsDelta: return "BPS"
        case .ips: return "IPS"
        case .ups: return "UPS"
        case .xdelta: return "XDelta"
        case .ppf: return "PPF"
        case .bsdiff: return "BSDiff"
        case .rup: return "Ninja (RUP)"
        }
    }

    static func encoder(for suffix: String) -> Self {
        switch suffix.lowercased() {
        case "ips": return .ips
        case "bps": return .bpsDelta
        case "delta", "dat", "xdelta": return .xdelta
        case "ppf": return .ppf
        case "bsdiff", "bdf": return .bsdiff
        default: return .unknown
        }
    }

    static func identify(_ file: URL) -> Self {
        var info = stat()
        guard stat(file.path, &info) == 0, info.st_mode & S_IFMT == S_IFREG,
              let handle = try? FileHandle(forReadingFrom: file) else { return .unknown }
        defer { try? handle.close() }
        guard let header = try? handle.read(upToCount: 8) else { return .unknown }
        for (prefix, format): (String, Self) in [("BSDIFF40", .bsdiff), ("NINJA2", .rup), ("PATCH", .ips),
                                                  ("BPS1", .bps), ("UPS1", .ups)] {
            if header.starts(with: prefix.utf8) { return format }
        }
        if header.count >= 5, header.starts(with: "PPF".utf8) { return .ppf }
        if header.count >= 4, header.starts(with: [0xd6, 0xc3, 0xc4]) { return .xdelta }
        return .unknown
    }
}

struct PatchError: LocalizedError {
    let message: String
    init(_ message: String) { self.message = message }
    var errorDescription: String? { message }
}

func validateOutput(_ url: URL, first: stat, second: stat) throws {
    var output = stat()
    guard stat(url.path, &output) == 0 else { return }
    guard output.st_mode & S_IFMT == S_IFREG,
          ![first, second].contains(where: { $0.st_dev == output.st_dev && $0.st_ino == output.st_ino }) else {
        throw PatchError("Choose an output file separate from both inputs.")
    }
}
