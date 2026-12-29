import Foundation
import PhotoReading
import ProbeCore

/// `--folder PATH [--limit N] [--out DIR]` runs in the terminal. With no arguments it opens the window.
@main
struct Entry {
    static func main() {
        let arguments = Array(CommandLine.arguments.dropFirst())
        guard arguments.contains("--folder") else { return ProbeApp.main() }
        Task {
            do {
                try await runFolder(arguments)
                exit(0)
            } catch {
                FileHandle.standardError.write(Data("\(error.localizedDescription)\n".utf8))
                exit(1)
            }
        }
        dispatchMain()
    }

    static func runFolder(_ arguments: [String]) async throws {
        func value(_ name: String) -> String? {
            guard let i = arguments.firstIndex(of: name), i + 1 < arguments.count else { return nil }
            return arguments[i + 1]
        }
        guard let path = value("--folder") else { throw Problem(errorDescription: "--folder needs a path.") }
        if let problem = PhotoReader.problem() { throw Problem(errorDescription: problem) }
        let set = try FolderSource.load(URL(fileURLWithPath: path), limit: value("--limit").flatMap(Int.init) ?? 200)
        guard !set.items.isEmpty else { throw Problem(errorDescription: "No photos found in that folder.") }
        let (records, summary) = try await ProbeRun()(set) { _ in }
        let page = try Report.write(records, summary, to: value("--out").map { URL(fileURLWithPath: $0) } ?? Report.home)
        print(summary.lines.joined(separator: "\n"))
        print("Report: \(page.path)")
    }

    struct Problem: LocalizedError { var errorDescription: String? }
}
