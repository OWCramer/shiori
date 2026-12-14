// This Source Code Form is subject to the terms of the Mozilla Public License, v. 2.0.
// If a copy of the MPL was not distributed with this file, You can obtain one at
// https://mozilla.org/MPL/2.0/.

#if !os(tvOS)
import Foundation
import ImageIO
import UniformTypeIdentifiers

/// One VNDB entry per result. Only a user-submitted search contacts VNDB, and
/// only the selected title, ID and cover are saved. No local folder, save or Steam ID is needed.
enum VNDBArtwork {
    struct Match: Identifiable, Hashable, Sendable {
        let id: String
        let title: String
        let original: String?
        let released: String?
        let thumbnail: URL
        let cover: URL
    }

    struct Page: Decodable {
        struct Entry: Decodable {
            struct Title: Decodable { let lang: String; let title: String }
            struct Cover: Decodable {
                let url: String
                let thumbnail: String?
                let sexual: Double?
                let violence: Double?
                let votecount: Int?
            }
            let id: String
            let title: String
            let alttitle: String?
            let titles: [Title]
            let released: String?
            let image: Cover?

            var match: Match? {
                guard VNDBArtwork.validID(id), let image,
                      image.sexual == 0, image.violence == 0, (image.votecount ?? 0) > 0,
                      let url = VNDBArtwork.imageURL(image.url) else { return nil }
                let thumbnail = image.thumbnail.flatMap(VNDBArtwork.imageURL) ?? url
                let english = titles.first { $0.lang == "en" }?.title ?? title
                let original = alttitle ?? title
                return Match(id: id, title: english, original: original == english ? nil : original,
                             released: released, thumbnail: thumbnail, cover: url)
            }
        }

        let results: [Entry]
        let more: Bool
    }

    static func validID(_ text: String) -> Bool {
        text.range(of: #"^v[1-9][0-9]{0,9}$"#, options: .regularExpression) != nil
    }

    static func entryID(_ query: String) -> String? {
        let text = query.lowercased()
        if validID(text) { return text }
        guard let url = URL(string: text), url.host == "vndb.org",
              ["http", "https"].contains(url.scheme), validID(url.lastPathComponent) else { return nil }
        return url.lastPathComponent
    }

    private static func imageURL(_ text: String) -> URL? {
        guard let url = URL(string: text), url.scheme == "https", url.host == "t.vndb.org",
              url.user == nil, url.password == nil, url.port == nil,
              url.path.hasPrefix("/cv/") || url.path.hasPrefix("/cv.t/") else { return nil }
        return url
    }

    @MainActor
    static func search(_ text: String, page: Int = 1) async throws -> (matches: [Match], more: Bool) {
        let query = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else { return ([], false) }
        #if DEBUG && os(iOS)
        if ScreenshotLibrary.isOn { return (ScreenshotLibrary.coverChoices(), false) }
        #endif
        let id = entryID(query)
        let result: Page = try await VNDBClient.query("vn", filters: [id == nil ? "search" : "id", "=", id ?? query],
            fields: "title,alttitle,titles.lang,titles.title,released,image.url,image.thumbnail,image.sexual,image.violence,image.votecount",
            page: page, results: 15, sort: id == nil ? "searchrank" : "id")
        return (result.results.compactMap(\.match), result.more)
    }

    /// Re-encode a single downsampled frame. Discard metadata and avoid persisting
    /// remote bytes or very large source images in the game folder.
    static func jpeg(from url: URL, thumbnail: Bool = false) async throws -> Data {
        #if DEBUG && os(iOS)
        if ScreenshotLibrary.isOn {
            guard url.isFileURL else { throw URLError(.notConnectedToInternet) }
            return try resize(url, thumbnail: thumbnail)
        }
        #endif
        guard imageURL(url.absoluteString) != nil else { throw URLError(.badURL) }
        let (file, response) = try await VNDBClient.session.download(from: url)
        defer { try? FileManager.default.removeItem(at: file) }
        try Task.checkCancellation()
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        guard status == 200 else { throw VNDBClient.Failure.status(status) }
        guard response.mimeType?.hasPrefix("image/") == true else { throw URLError(.cannotDecodeContentData) }
        return try resize(file, thumbnail: thumbnail)
    }

    private static func resize(_ file: URL, thumbnail: Bool) throws -> Data {
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: thumbnail ? 300 : 1500,
        ]
        let output = NSMutableData()
        guard let size = try file.resourceValues(forKeys: [.fileSizeKey]).fileSize, size <= 16 << 20,
              let source = CGImageSourceCreateWithURL(file as CFURL, nil),
              let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary),
              let destination = CGImageDestinationCreateWithData(output, UTType.jpeg.identifier as CFString, 1, nil)
        else { throw URLError(.cannotDecodeContentData) }
        CGImageDestinationAddImage(destination, image, [kCGImageDestinationLossyCompressionQuality: 0.9] as CFDictionary)
        guard CGImageDestinationFinalize(destination) else { throw URLError(.cannotDecodeContentData) }
        return output as Data
    }
}
#endif
