import Foundation

/// Finds the lead photo of a word's Wikipedia article. Contacts Wikipedia only when called.
struct PhotoService: Sendable {
    private static let defaultSession: URLSession = {
        let configuration = URLSessionConfiguration.default
        configuration.timeoutIntervalForRequest = 10
        // Wikipedia sets a cookie with a unique ID that lasts a year.
        configuration.httpCookieStorage = nil
        configuration.httpCookieAcceptPolicy = .never
        return URLSession(configuration: configuration)
    }()

    private let session: URLSession

    init(session: URLSession = Self.defaultSession) {
        self.session = session
    }

    func photo(for word: String) async -> PhotoResult {
        do {
            let article = try await page([
                "titles": word,
                "redirects": "1",
                "prop": "pageimages|pageprops|info",
                "piprop": "name",
                "ppprop": "disambiguation",
                "inprop": "url",
            ])
            guard let article, article.pageprops?.disambiguation == nil,
                  let fileName = article.pageimage, let pageURL = Self.secureURL(article.fullurl)
            else { return .none }

            // Files hosted on Wikimedia Commons are marked "missing" here but still have imageinfo.
            let file = try await page([
                "titles": "File:" + fileName,
                "prop": "imageinfo",
                "iiprop": "url|extmetadata",
                "iiurlwidth": "640",
                "iiextmetadatafilter": "Artist|Attribution|LicenseShortName|LicenseUrl",
            ])
            guard let image = file?.imageinfo?.first, let imageURL = Self.secureURL(image.thumburl),
                  let sourceURL = Self.secureURL(image.descriptionurl),
                  let license = (image.credit?.license?.value).map(Self.plainText), !license.isEmpty
            else { return .none }

            // Attribution is the exact credit line that some authors require.
            let credits = [image.credit?.attribution, image.credit?.artist]
            let author = credits.compactMap { $0.map { Self.plainText($0.value) } }.first { !$0.isEmpty }
            return .photo(WikiPhoto(
                imageURL: imageURL,
                pageURL: pageURL,
                sourceURL: sourceURL,
                author: author,
                license: license,
                licenseURL: Self.secureURL(image.credit?.licenseURL?.value)
            ))
        } catch {
            return .failed
        }
    }

    /// The image file, or nil if the network failed.
    func imageData(for photo: WikiPhoto) async -> Data? {
        try? await load(photo.imageURL)
    }

    private func page(_ parameters: [String: String]) async throws -> Response.Page? {
        var components = URLComponents(string: "https://en.wikipedia.org/w/api.php")!
        let common = ["action": "query", "format": "json", "formatversion": "2"]
        // Sorted, because a stable address lets URLCache find the response again.
        components.queryItems = parameters.merging(common) { value, _ in value }
            .sorted { $0.key < $1.key }
            .map { URLQueryItem(name: $0.key, value: $0.value) }
        // URLComponents leaves "+" alone, and servers read it as a space.
        components.percentEncodedQuery = components.percentEncodedQuery?.replacing("+", with: "%2B")

        let data = try await load(components.url!)
        return try JSONDecoder().decode(Response.self, from: data).query.pages.first
    }

    private func load(_ url: URL) async throws -> Data {
        var request = URLRequest(url: url)
        request.setValue("DictionaryFree/1.0 (https://github.com/jack2000-dev/dictionary-free)",
                         forHTTPHeaderField: "User-Agent")
        let (data, response) = try await session.data(for: request)
        guard (response as? HTTPURLResponse)?.statusCode == 200 else { throw URLError(.badServerResponse) }
        return data
    }

    /// Many licence links still use http, although their sites support https.
    private static func secureURL(_ text: String?) -> URL? {
        guard var text else { return nil }
        if text.hasPrefix("http://") { text = "https://" + text.dropFirst("http://".count) }
        guard let url = URL(string: text), url.scheme == "https" else { return nil }
        return url
    }

    private static func plainText(_ html: String) -> String {
        let entities = ["amp": "&", "lt": "<", "gt": ">", "quot": "\"", "apos": "'", "nbsp": " "]
        return html
            // Wikimedia repeats some names in hidden elements.
            .replacing(/<(\w+)[^>]*display:\s*none[^>]*>.*?<\/\1>/.dotMatchesNewlines().ignoresCase(), with: "")
            .replacing(/<style.*?<\/style>/.dotMatchesNewlines().ignoresCase(), with: "")
            .replacing(/<\/?(br|p|div|li|ul|ol|td|th|tr|table)\b[^>]*>/.ignoresCase(), with: " ")
            .replacing(/<[^>]*>/, with: "")
            .replacing(/&(?:#x([0-9a-f]+)|#([0-9]+)|([a-z]+));/.ignoresCase()) { match in
                let (whole, hex, decimal, name) = match.output
                if let name { return entities[String(name)] ?? String(whole) }
                let code = hex.flatMap { UInt32($0, radix: 16) } ?? decimal.flatMap { UInt32($0) }
                return code.flatMap(Unicode.Scalar.init).map { String(Character($0)) } ?? String(whole)
            }
            .split(whereSeparator: \.isWhitespace)
            .joined(separator: " ")
    }
}

private struct Response: Decodable {
    struct Query: Decodable {
        let pages: [Page]
    }

    struct Page: Decodable {
        let fullurl: String?
        let pageimage: String?
        let pageprops: Properties?
        let imageinfo: [Image]?
    }

    struct Properties: Decodable {
        let disambiguation: String?
    }

    struct Image: Decodable {
        let thumburl: String?
        let descriptionurl: String?
        let credit: Credit?

        enum CodingKeys: String, CodingKey { case thumburl, descriptionurl, credit = "extmetadata" }

        init(from decoder: any Decoder) throws {
            let values = try decoder.container(keyedBy: CodingKeys.self)
            thumburl = try values.decodeIfPresent(String.self, forKey: .thumburl)
            descriptionurl = try values.decodeIfPresent(String.self, forKey: .descriptionurl)
            // Wikipedia sends an empty array instead of an object when a file has no credit.
            credit = try? values.decode(Credit.self, forKey: .credit)
        }
    }

    struct Credit: Decodable {
        struct Field: Decodable { let value: String }

        let artist: Field?
        let attribution: Field?
        let license: Field?
        let licenseURL: Field?

        enum CodingKeys: String, CodingKey {
            case artist = "Artist", attribution = "Attribution", license = "LicenseShortName", licenseURL = "LicenseUrl"
        }
    }

    let query: Query
}
