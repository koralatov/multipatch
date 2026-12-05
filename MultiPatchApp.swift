import AppKit
import SwiftUI
import UniformTypeIdentifiers

private enum Encoder: String, CaseIterable {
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

@MainActor
private final class PatchSession: ObservableObject {
    @Published var creating = false
    @Published var encoder = Encoder.delta
    @Published var patch: URL?
    @Published var patchType = ""
    @Published var original: URL?
    @Published var modified: URL?
    @Published var status = ""
    @Published var saved: URL?
    @Published var job: MPJob?
    @Published var ignoreChecksum = false

    var ready: Bool { original != nil && (creating ? modified != nil : patch != nil && !patchType.isEmpty) && job == nil }

    func choose(_ accept: @escaping (URL) -> Void) {
        guard job == nil else { return }
        let panel = NSOpenPanel()
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = false
        guard let window = NSApp.keyWindow ?? NSApp.mainWindow else { return }
        panel.beginSheetModal(for: window) { response in
            if response == .OK, let url = panel.url { accept(url) }
        }
    }

    func open(_ url: URL) {
        guard job == nil else { return }
        creating = false
        patch = url
        ignoreChecksum = false
        saved = nil
        patchType = ""
        status = "Checking patch…"
        Task {
            let type = await Task.detached { MPPatchTypeName(url.path) }.value
            guard patch == url else { return }
            patchType = type
            status = type.isEmpty ? "Unsupported patch format." : type + " patch selected."
        }
    }

    func run() {
        guard ready, let source = original, let first = creating ? original : patch,
              let second = creating ? modified : original, let window = NSApp.keyWindow else { return }
        let panel = NSSavePanel()
        let suffix = creating ? encoder.suffix : source.pathExtension
        if !suffix.isEmpty, let type = UTType(filenameExtension: suffix) { panel.allowedContentTypes = [type] }
        let name = source.deletingPathExtension().lastPathComponent + (creating ? "" : " (patched)")
        panel.nameFieldStringValue = suffix.isEmpty ? name : name + "." + suffix
        panel.beginSheetModal(for: window) { response in
            guard response == .OK, let destination = panel.url else { return }
            let work = MPJob()
            self.job = work
            self.saved = nil
            self.status = self.creating ? "Creating patch…" : "Applying patch…"
            work.start(create: self.creating, format: MPEncoder(self.encoder.suffix, self.encoder == .linear),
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

private struct FileRow: View {
    let title: String
    let url: URL?
    let choose: () -> Void
    let accept: (URL) -> Void

    var body: some View {
        LabeledContent(title) {
            HStack {
                Text(url?.lastPathComponent ?? "Choose a file")
                    .foregroundStyle(url == nil ? .secondary : .primary)
                    .lineLimit(1).truncationMode(.middle).help(url?.path ?? title)
                Spacer()
                Button("Choose…", action: choose).accessibilityLabel("Choose " + title.lowercased())
            }
            .dropDestination(for: URL.self) { urls, _ in
                guard urls.count == 1, let file = urls.first, file.isFileURL else { return false }
                accept(file)
                return true
            }
        }
    }
}

@MainActor
private struct PatchWindow: View {
    @ObservedObject var session: PatchSession

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Group {
                Picker("Operation", selection: $session.creating) {
                    Text("Apply Patch").tag(false)
                    Text("Create Patch").tag(true)
                }.pickerStyle(.segmented).labelsHidden()
                Form {
                    if !session.creating {
                        FileRow(title: "Patch", url: session.patch, choose: { session.choose(session.open) }, accept: session.open)
                    }
                    FileRow(title: "Original file", url: session.original,
                            choose: { session.choose { session.original = $0 } }, accept: { session.original = $0 })
                    if session.creating {
                        FileRow(title: "Modified file", url: session.modified,
                                choose: { session.choose { session.modified = $0 } }, accept: { session.modified = $0 })
                        Picker("Format", selection: $session.encoder) {
                            ForEach(Encoder.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                        }
                    } else if session.patchType == "XDelta" {
                        Toggle("Ignore checksum for this patch", isOn: $session.ignoreChecksum)
                    }
                }
            }.disabled(session.job != nil)
            HStack {
                if session.job != nil { ProgressView().controlSize(.small).accessibilityLabel(session.status) }
                Text(session.status).font(.callout).textSelection(.enabled)
                Spacer()
                if let saved = session.saved {
                    Button("Show in Finder") { NSWorkspace.shared.activateFileViewerSelecting([saved]) }
                }
                if let job = session.job {
                    Button("Cancel") { job.cancel() }.keyboardShortcut(.cancelAction)
                } else {
                    Button(session.creating ? "Create Patch…" : "Apply Patch…") { session.run() }
                        .keyboardShortcut(.defaultAction).disabled(!session.ready)
                }
            }
        }
        .padding(20).frame(minWidth: 480, idealWidth: 560, minHeight: 225)
        .onOpenURL { session.open($0) }
        .onDisappear { session.job?.cancel() }
    }
}

@main
@MainActor
struct MultiPatchApp: App {
    @StateObject private var session = PatchSession()

    var body: some Scene {
        Window("MultiPatch", id: "patch") { PatchWindow(session: session) }
            .commands {
                CommandGroup(after: .newItem) {
                    Button("Open Patch…") { session.choose(session.open) }
                        .keyboardShortcut("o").disabled(session.job != nil)
                    Button("Create Patch") { session.creating = true }.disabled(session.job != nil)
                }
            }
    }
}
