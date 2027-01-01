import Foundation
import Testing
@testable import DictionaryFree

@Suite struct PhotoServiceTests {
    private let service: PhotoService

    init() {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [WikipediaStub.self]
        service = PhotoService(session: URLSession(configuration: configuration))
    }

    @Test func photoHasItsCredit() async throws {
        #expect(await service.photo(for: "bridge") == .photo(WikiPhoto(
            imageURL: try #require(URL(string: "https://upload.example/bridge.jpg")),
            pageURL: try #require(URL(string: "https://en.wikipedia.org/wiki/Bridge")),
            sourceURL: try #require(URL(string: "https://commons.example/File:Bridge.jpg")),
            author: "Ann & Bob Ünal from <Flickr>",
            license: "CC BY-SA 3.0",
            licenseURL: URL(string: "https://creativecommons.org/licenses/by-sa/3.0/")
        )))
    }

    @Test func requiredCreditLineComesFirst() async throws {
        guard case .photo(let photo) = await service.photo(for: "attribution") else {
            Issue.record("No photo")
            return
        }
        #expect(photo.author == "Ann - ann.example")
    }

    /// The stub only knows this title, so a badly encoded "+" or "&" fails.
    @Test func symbolsInTheWordAreEncoded() async {
        #expect(await service.photo(for: "salt & pepper+") == .none)
    }

    @Test(arguments: ["mercury", "no page", "no image", "no licence", "no credit", "unsafe image"])
    func wordWithoutUsablePhoto(_ word: String) async {
        #expect(await service.photo(for: word) == .none)
    }

    @Test(arguments: ["offline", "offline later", "server error", "not json"])
    func failure(_ word: String) async {
        #expect(await service.photo(for: word) == .failed)
    }
}

/// Answers by title from fixed data. It has no mutable state, so tests can run in parallel.
private final class WikipediaStub: URLProtocol {
    private static func article(_ fields: String) -> String {
        #"{"query":{"pages":[{"fullurl":"https://en.wikipedia.org/wiki/Bridge",\#(fields)}]}}"#
    }

    private static func file(_ credit: String, image: String = "https://upload.example/bridge.jpg") -> String {
        #"{"query":{"pages":[{"missing":true,"imageinfo":[{"thumburl":"\#(image)","descriptionurl":"https://commons.example/File:Bridge.jpg","extmetadata":\#(credit)}]}]}}"#
    }

    private static let credit = #"""
        {"Artist":{"value":"<p><a href=\"//x\" title=\"a\">Ann</a> &amp; Bob&#160;&#xDC;nal<br>from &lt;Flickr&gt;</p>\#
        <span style=\"display: none;\">Ann</span>"},\#
        "LicenseShortName":{"value":"CC BY-SA 3.0"},\#
        "LicenseUrl":{"value":"http://creativecommons.org/licenses/by-sa/3.0/"}}
        """#

    private static let responses = [
        "bridge": article(#""pageimage":"Bridge_&_river+1.jpg""#),
        "File:Bridge_&_river+1.jpg": file(credit),
        "salt & pepper+": article(#""pageid":1"#),
        "mercury": article(#""pageimage":"M.jpg","pageprops":{"disambiguation":""}"#),
        "no page": #"{"query":{"pages":[{"title":"No page","missing":true}]}}"#,
        "no image": article(#""pageid":1"#),
        "no licence": article(#""pageimage":"L.jpg""#),
        "File:L.jpg": file(#"{"Artist":{"value":"Ann"}}"#),
        "no credit": article(#""pageimage":"C.jpg""#),
        "File:C.jpg": file("[]"),
        "unsafe image": article(#""pageimage":"U.jpg""#),
        "File:U.jpg": file(credit, image: "ftp://upload.example/bridge.jpg"),
        "offline later": article(#""pageimage":"Offline.jpg""#),
        "attribution": article(#""pageimage":"A.jpg""#),
        "File:A.jpg": file(#"{"Artist":{"value":"Ann"},"Attribution":{"value":"Ann - ann.example"},"LicenseShortName":{"value":"CC BY 3.0"}}"#),
        "not json": "<html>",
    ]

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func stopLoading() {}

    override func startLoading() {
        let url = request.url!
        // Servers read "+" as a space.
        let query = url.query(percentEncoded: true)!.replacing("+", with: "%20")
        let title = URLComponents(string: "?" + query)!.queryItems!.first { $0.name == "titles" }!.value!
        let hasUserAgent = request.value(forHTTPHeaderField: "User-Agent")?.hasPrefix("DictionaryFree/") == true
        let body = Self.responses[title]

        guard body != nil || title == "server error" else {
            client?.urlProtocol(self, didFailWithError: URLError(.notConnectedToInternet))
            return
        }
        let status = body != nil && hasUserAgent ? 200 : 503
        let response = HTTPURLResponse(url: url, statusCode: status, httpVersion: nil, headerFields: nil)!
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: Data((body ?? "").utf8))
        client?.urlProtocolDidFinishLoading(self)
    }
}
