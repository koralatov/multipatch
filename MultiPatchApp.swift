import AppKit
import SwiftUI

private struct FileRow: View {
    let title: String
    let url: URL?
    let choose: () -> Void
    let accept: (URL) -> Void

    var body: some View {
        GridRow {
            Text(title).gridColumnAlignment(.trailing).accessibilityHidden(true)
            Text(url?.lastPathComponent ?? "No file selected")
                .foregroundStyle(.primary)
                .lineLimit(1).truncationMode(.middle).help(url?.path ?? title)
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityHidden(true)
            Button("Choose…", action: choose)
                .accessibilityLabel("Choose " + title.lowercased())
                .accessibilityValue(url?.path ?? "No file selected")
        }
        .dropDestination(for: URL.self) { urls, _ in
            guard urls.count == 1, let file = urls.first, file.isFileURL else { return false }
            accept(file)
            return true
        }
    }
}

// The hosting view is a separate accessibility group in an AppKit window.
private struct WindowContentLabel: NSViewRepresentable {
    let title: String

    final class LabelView: NSView {
        var title = "" {
            didSet { window?.contentView?.setAccessibilityLabel(title) }
        }
        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            window?.contentView?.setAccessibilityLabel(title)
        }
    }

    func makeNSView(context: Context) -> LabelView { LabelView() }
    func updateNSView(_ view: LabelView, context: Context) { view.title = title }
}

@MainActor
private struct PatchWindow: View {
    @ObservedObject var session: PatchSession

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Group {
                Picker("Operation", selection: $session.operation) {
                    ForEach(PatchOperation.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                }.pickerStyle(.segmented).labelsHidden()
                Grid(alignment: .leading, horizontalSpacing: 12, verticalSpacing: 10) {
                    if !session.creating {
                        FileRow(title: "Patch", url: session.patch, choose: { session.choose("Choose a Patch", accept: session.open) }, accept: session.open)
                    }
                    FileRow(title: "Original file", url: session.original,
                            choose: { session.choose("Choose the Original File") { session.original = $0 } }, accept: { session.original = $0 })
                    if session.creating {
                        FileRow(title: "Modified file", url: session.modified,
                                choose: { session.choose("Choose the Modified File") { session.modified = $0 } }, accept: { session.modified = $0 })
                        GridRow {
                            Text("Format").accessibilityHidden(true)
                            Picker("Patch format", selection: $session.encoder) {
                                ForEach(Encoder.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                            }
                            .pickerStyle(.radioGroup)
                            .labelsHidden()
                            .gridCellColumns(2)
                        }
                    } else if session.patchType == "XDelta" {
                        VStack(alignment: .leading, spacing: 4) {
                            Toggle("Ignore checksum for this patch", isOn: $session.ignoreChecksum)
                            if session.ignoreChecksum {
                                Text("The result may be incorrect if the original file is a different version.")
                                    .font(.callout).foregroundStyle(.primary)
                            }
                        }
                    }
                }
            }.disabled(session.job != nil)
            Divider()
            HStack {
                if session.job != nil { ProgressView().controlSize(.small).accessibilityLabel(session.status) }
                if !session.status.isEmpty { Text(session.status).font(.callout).textSelection(.enabled) }
                Spacer()
                if let saved = session.saved {
                    Button("Show in Finder") { NSWorkspace.shared.activateFileViewerSelecting([saved]) }
                }
                if let job = session.job {
                    Button("Cancel") { job.cancel() }.keyboardShortcut(.cancelAction)
                } else {
                    Button(session.creating ? "Create Patch…" : "Apply Patch…") { session.run() }
                        .accessibilityIdentifier("runPatch")
                        .keyboardShortcut(.defaultAction).disabled(!session.ready)
                }
            }
        }
        .padding(20).frame(minWidth: 480, idealWidth: 560)
        .fixedSize(horizontal: false, vertical: true)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(session.operation.rawValue)
        .background(WindowContentLabel(title: session.operation.rawValue))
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
            .defaultSize(width: 560, height: 240)
            .windowResizability(.contentSize)
            .commands {
                CommandGroup(replacing: .help) {
                    Button("MultiPatch Help") { NSApp.showHelp(nil) }
                        .keyboardShortcut("?")
                }
                CommandGroup(after: .newItem) {
                    Button("Open Patch…") { session.choose("Choose a Patch", accept: session.open) }
                        .keyboardShortcut("o").disabled(session.job != nil)
                    Button("Create Patch") { session.operation = .create }.disabled(session.job != nil)
                }
            }
    }
}
