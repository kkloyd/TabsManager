import Foundation

/// Builds Velja's documented multi-URL request, always showing its browser picker.
/// https://sindresorhus.com/velja#scripting
public enum VeljaRequest {
    public static let bundleIdentifier = "com.sindresorhus.Velja"

    public static func openURL(for urls: [URL]) throws -> URL {
        guard !urls.isEmpty else { throw VeljaRequestError.emptySelection }

        for url in urls {
            guard let scheme = url.scheme?.lowercased(),
                  ["http", "https"].contains(scheme),
                  let host = url.host, !host.isEmpty else {
                throw VeljaRequestError.unsupportedURL
            }
        }

        var components = URLComponents()
        components.scheme = "velja"
        components.path = "open"
        components.queryItems = urls.map {
            URLQueryItem(name: "url", value: $0.absoluteString)
        } + [URLQueryItem(name: "prompt", value: nil)]
        // Also preserve literal plus signs if the recipient uses form-style decoding.
        components.percentEncodedQuery = components.percentEncodedQuery?.replacing("+", with: "%2B")

        guard let request = components.url else { throw VeljaRequestError.invalidRequest }
        return request
    }
}
