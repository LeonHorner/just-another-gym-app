import Foundation

/// The link to a reference video of a variant. Only web addresses are kept, so that a link from an
/// imported file cannot open another app, dial a number or point to a file.
public enum ReferenceVideoLink {
    /// The link for `text`, or nil when `text` is empty or no web address. An address without a
    /// scheme, such as "example.com/video", gets "https://".
    public static func url(from text: String) -> URL? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, !trimmed.contains(where: \.isWhitespace) else { return nil }
        for scheme in ["https://", "http://"] {
            if let prefix = trimmed.range(of: scheme, options: [.anchored, .caseInsensitive]) {
                // The scheme is written in lower case, because Android only opens such a link.
                return webAddress(scheme + trimmed[prefix.upperBound...])
            }
        }
        // Another scheme, or text such as "tel:123" that only becomes an address by adding one.
        guard !trimmed.contains("://"),
            let url = webAddress("https://" + trimmed),
            let components = URLComponents(url: url, resolvingAgainstBaseURL: false),
            components.user == nil,
            let host = components.host,
            host.contains(".") || host == "localhost"
        else { return nil }
        return url
    }

    /// The link for `url`, or nil when `url` is no web address.
    public static func url(from url: URL?) -> URL? {
        url.flatMap { self.url(from: $0.absoluteString) }
    }

    /// Whether `text` can be saved as a link: it is empty or a web address.
    public static func isValid(_ text: String) -> Bool {
        text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || url(from: text) != nil
    }

    /// The address `text` when it has the scheme http or https and a host.
    private static func webAddress(_ text: String) -> URL? {
        guard let url = URL(string: text),
            let components = URLComponents(url: url, resolvingAgainstBaseURL: false),
            let scheme = components.scheme,
            scheme == "https" || scheme == "http",
            let host = components.host,
            !host.isEmpty
        else { return nil }
        return url
    }
}
