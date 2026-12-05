import AppKit
import SwiftUI
import UniformTypeIdentifiers

enum Encoder: String, CaseIterable {
    case delta = "BPS (Delta)", linear = "BPS (Linear)", ips = "IPS", ppf = "PPF", xd = "XDelta", bsd = "BSDiff"

    var suffix: String {
        switch self {
        case .delta, .linear: return "bps"
        case .ips: return "ips"
        case .ppf: return "ppf"
        case .xd: return "delta"
        case .bsd: return "bdf"
        }
    }
}

enum PatchOperation: String, CaseIterable {
    case apply = "Apply Patch"
    case create = "Create Patch"
}

@MainActor
final class PatchSession: ObservableObject {
    @Published var operation = PatchOperation.apply {
        didSet {
            guard oldValue != operation else { return }
            clearResult()
            ignoreChecksum = false
        }
    }
    var creating: Bool { operation == .create }
    private var inspection: Task<Void, Never>?

    private func clearResult() {
        status = ""
        saved = nil
    }
    @Published var encoder = Encoder.delta { didSet { clearResult() } }
    @Published var patch: URL?
    @Published var patchType = ""
    @Published var original: URL? { didSet { clearResult() } }
    @Published var modified: URL? { didSet { clearResult() } }
    @Published var status = ""
    @Published var saved: URL?
    @Published var job: PatchJob?
    @Published var ignoreChecksum = false

    var ready: Bool { original != nil && (creating ? modified != nil : patch != nil && !patchType.isEmpty) && job == nil }

    func choose(_ title: String, accept: @escaping (URL) -> Void) {
        guard job == nil else { return }
        let panel = NSOpenPanel()
        panel.title = title
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = false
        guard let window = NSApp.keyWindow ?? NSApp.mainWindow else { return }
        panel.beginSheetModal(for: window) { response in
            if response == .OK, let url = panel.url { accept(url) }
        }
    }

    func open(_ url: URL) {
        guard job == nil else { return }
        operation = .apply
        patch = url
        ignoreChecksum = false
        saved = nil
        patchType = ""
        status = "Checking patch…"
        inspection?.cancel()
        inspection = Task {
            let type = await Task.detached { PatchFormat.identify(url).name }.value
            guard !Task.isCancelled, patch == url else { return }
            patchType = type
            if !creating { status = type.isEmpty ? "Choose a supported patch file." : type + " patch selected." }
        }
    }

    func run() {
        guard ready, let source = original, let first = creating ? original : patch,
              let second = creating ? modified : original, let window = NSApp.keyWindow else { return }
        let panel = NSSavePanel()
        panel.title = creating ? "Save Patch" : "Save Patched File"
        panel.nameFieldLabel = creating ? "Save patch as:" : "Save patched file as:"
        let suffix = creating ? encoder.suffix : source.pathExtension
        if !suffix.isEmpty, let type = UTType(filenameExtension: suffix) { panel.allowedContentTypes = [type] }
        let name = source.deletingPathExtension().lastPathComponent + (creating ? "" : " (patched)")
        panel.nameFieldStringValue = suffix.isEmpty ? name : name + "." + suffix
        panel.beginSheetModal(for: window) { response in
            guard response == .OK, let destination = panel.url else { return }
            let work = PatchJob()
            self.job = work
            self.saved = nil
            self.status = self.creating ? "Creating patch…" : "Applying patch…"
            work.start(create: self.creating, format: self.encoder == .linear ? .bps : .encoder(for: self.encoder.suffix),
                       first: first, second: second, destination: destination, ignoreChecksum: self.ignoreChecksum) { ok, message in
                self.saved = ok ? destination : nil
                self.status = message.isEmpty ? "Saved " + destination.lastPathComponent : message
                self.job = nil
                self.ignoreChecksum = false
                if let window = NSApp.mainWindow {
                    NSAccessibility.post(element: window, notification: .announcementRequested,
                        userInfo: [.announcement: self.status, .priority: NSAccessibilityPriorityLevel.medium.rawValue])
                }
            }
        }
    }
}
