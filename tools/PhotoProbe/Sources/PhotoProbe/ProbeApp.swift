import ProbeCore
import PhotoReading
import SwiftUI

struct ProbeApp: App {
    @State private var model = ProbeModel()

    var body: some Scene {
        Window("PhotoProbe", id: "main") {
            ProbeView(model: model).frame(width: 480).padding(32)
        }
        .windowResizability(.contentSize)
    }
}

@MainActor @Observable
final class ProbeModel {
    enum Phase {
        case ready
        case running(done: Int, of: Int)
        case finished([String], URL)
        case stopped(String, offerSettings: Bool)
    }

    var phase = Phase.ready
    var limit = 200
    var cameraOnly = true
    var download = false
    private var task: Task<Void, Never>?

    func start() {
        task = Task {
            if let problem = PhotoReader.problem() { phase = .stopped(problem, offerSettings: false); return }
            guard await LibrarySource.authorize() else {
                phase = .stopped("PhotoProbe needs full access to Photos to pick a fair sample. It only reads.", offerSettings: true)
                return
            }
            let (limit, cameraOnly, download) = (limit, cameraOnly, download)
            phase = .running(done: 0, of: limit)
            let set = await Task.detached { LibrarySource.load(limit: limit, cameraOnly: cameraOnly, download: download) }.value
            guard !set.items.isEmpty else { phase = .stopped("There are no photos to sample.", offerSettings: false); return }
            let count = set.items.count
            phase = .running(done: 0, of: count)
            do {
                let (records, summary) = try await ProbeRun()(set) { done in
                    await MainActor.run { self.phase = .running(done: done, of: count) }
                }
                phase = .finished(summary.lines, try Report.write(records, summary))
            } catch {
                phase = .stopped("Couldn't finish the test: \(error.localizedDescription)", offerSettings: false)
            }
        }
    }

    /// Stops early and still reports on the photos already read.
    func stop() { task?.cancel() }
}

struct ProbeView: View {
    @Bindable var model: ProbeModel
    @Environment(\.openURL) private var openURL

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            Text("PhotoProbe").font(.system(size: 32, design: .serif))
            switch model.phase {
            case .ready:
                Text("Reads a sample of your photos with the model built into this Mac, checks its activity tags with a second small model, and shows how good they are and how long a full library would take.")
                Text("It never changes Photos and sends nothing anywhere.").foregroundStyle(.secondary)
                Picker("Photos to sample", selection: $model.limit) {
                    Text("50").tag(50)
                    Text("200").tag(200)
                    Text("500").tag(500)
                }.pickerStyle(.segmented)
                Toggle("Only photos with a location (skips most saved images)", isOn: $model.cameraOnly)
                Toggle("Download missing photos from your iCloud", isOn: $model.download)
                Button("Start") { model.start() }.keyboardShortcut(.defaultAction).controlSize(.large)
            case .running(let done, let total):
                ProgressView(value: Double(done), total: Double(max(total, 1))) { Text("Read \(done) of \(total)") }
                Button("Stop and show what's done") { model.stop() }
            case .finished(let lines, let page):
                VStack(alignment: .leading, spacing: 6) { ForEach(lines, id: \.self) { Text($0) } }.textSelection(.enabled)
                HStack {
                    Button("Open report") { openURL(page) }.keyboardShortcut(.defaultAction)
                    Button("Show in Finder") { NSWorkspace.shared.activateFileViewerSelecting([page]) }
                    Button("Run again") { model.phase = .ready }
                }
                Text("The report contains your photos. Delete its folder when you're done.").foregroundStyle(.secondary)
            case .stopped(let reason, let offerSettings):
                Text(reason)
                HStack {
                    if offerSettings {
                        Button("Open Privacy Settings") { openURL(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Photos")!) }
                    }
                    Button("Try again") { model.phase = .ready }
                }
            }
        }
        .fixedSize(horizontal: false, vertical: true)
    }
}
