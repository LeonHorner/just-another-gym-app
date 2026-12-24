import SwiftUI
import UIKit

/// Names and writes the backup file that is saved or shared.
enum BackupFile {
    static func name(at date: Date, timeZone: TimeZone = .current) -> String {
        let day = date.formatted(Date.ISO8601FormatStyle(timeZone: timeZone).year().month().day())
        return "just-another-gym-app-backup-\(day).json"
    }

    static func writeTemporary(_ data: Data, at date: Date) throws -> URL {
        let url = FileManager.default.temporaryDirectory.appending(path: name(at: date))
        try data.write(to: url, options: .atomic)
        return url
    }
}

/// System share sheet for files. Reports whether they were handed over, which `ShareLink` does not.
struct FileShareSheet: UIViewControllerRepresentable {
    let urls: [URL]
    let onFinish: (_ completed: Bool) -> Void

    init(url: URL, onFinish: @escaping (_ completed: Bool) -> Void) {
        self.init(urls: [url], onFinish: onFinish)
    }

    init(urls: [URL], onFinish: @escaping (_ completed: Bool) -> Void) {
        self.urls = urls
        self.onFinish = onFinish
    }

    func makeUIViewController(context: Context) -> UIActivityViewController {
        let controller = UIActivityViewController(activityItems: urls, applicationActivities: nil)
        controller.completionWithItemsHandler = { _, completed, _, _ in
            onFinish(completed)
        }
        return controller
    }

    func updateUIViewController(_ controller: UIActivityViewController, context: Context) {}
}
