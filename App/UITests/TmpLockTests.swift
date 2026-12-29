import XCTest

@MainActor
final class TmpLockTests: XCTestCase {
    func testStale() throws {
        var log = ""
        for rest in [30, 90, 150] {
            let app = XCUIApplication()
            app.launchEnvironment["TMP_REST"] = "\(rest)"
            app.launch()
            sleep(6)
            let note = try String(contentsOfFile: "/tmp/la-note-\(rest).txt", encoding: .utf8)
            let end = Double(note.split(separator: " ")[2]) ?? 0
            let lock = NSSelectorFromString("pressLockButton")
            XCUIDevice.shared.perform(lock)
            sleep(2)
            XCUIDevice.shared.perform(lock)
            sleep(3)
            var last = ""
            while Date().timeIntervalSince1970 < end + 150 {
                let image = XCUIScreen.main.screenshot().image
                let offset = Int(Date().timeIntervalSince1970 - end)
                let (green, bright) = measure(image)
                let kind = bright < 4 ? "dark" : green > 0.03 ? "green" : "normal"
                log += "rest \(rest) offset \(offset) green \(green) bright \(bright) \(kind)\n"
                if kind != last {
                    let format = UIGraphicsImageRendererFormat()
                    format.scale = 1
                    try UIGraphicsImageRenderer(size: image.size, format: format).image { _ in
                        image.draw(in: CGRect(origin: .zero, size: image.size))
                    }.jpegData(compressionQuality: 0.7)?
                        .write(to: URL(fileURLWithPath: "/tmp/la-\(rest)-\(offset)-\(kind).jpg"))
                    last = kind
                }
                if kind == "dark" { XCUIDevice.shared.perform(lock) }
                if kind == "normal" && offset > 5 { break }
                sleep(4)
            }
            try log.write(toFile: "/tmp/la-log.txt", atomically: true, encoding: .utf8)
            XCUIDevice.shared.press(.home)
            sleep(2)
        }
    }

    private func measure(_ image: UIImage) -> (Double, Double) {
        let width = 60
        let height = 130
        var pixels = [UInt8](repeating: 0, count: width * height * 4)
        let context = CGContext(
            data: &pixels, width: width, height: height, bitsPerComponent: 8,
            bytesPerRow: width * 4, space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        context?.draw(image.cgImage!, in: CGRect(x: 0, y: 0, width: width, height: height))
        var green = 0
        var sum = 0
        for i in stride(from: 0, to: pixels.count, by: 4) {
            let (r, g, b) = (Int(pixels[i]), Int(pixels[i + 1]), Int(pixels[i + 2]))
            sum += r + g + b
            if abs(r - 18) < 25, abs(g - 107) < 25, abs(b - 46) < 25 { green += 1 }
        }
        return (Double(green) / Double(width * height), Double(sum) / Double(width * height * 3))
    }
}
