// This Source Code Form is subject to the terms of the Mozilla Public License, v. 2.0.
// If a copy of the MPL was not distributed with this file, You can obtain one at
// https://mozilla.org/MPL/2.0/.

#if !os(tvOS)
import Foundation
import ImageIO
import UniformTypeIdentifiers

/// One VNDB entry per result. Only a user-submitted search contacts VNDB, and
/// only the selected entry's cover and details are saved. No local folder, save or Steam ID is needed.
enum VNDBArtwork {
    struct Match: Identifiable, Hashable, Sendable {
        let id: String
        let title: String
        let original: String?
        let released: String?
        let thumbnail: URL
        let cover: URL
        let details: Details
    }

    /// What a local game's page says about the novel, kept with the import for offline use.
    struct Details: Codable, Hashable, Sendable {
        let id: String
        var original: String?
        var developers: [String] = []
        var released: String?
        /// Readers' average time, when any have reported one.
        var minutes: Int?
        /// VNDB's own estimate, 1 (under 2 hours) to 5 (over 50).
        var length: Int?
        var description: String?

        /// VNDB dates can stop at the year or month, or say "TBA".
        var year: String? {
            released.flatMap { $0.range(of: #"^\d{4}(-|$)"#, options: .regularExpression) == nil ? nil : String($0.prefix(4)) }
        }

        var lengthText: String? {
            if let minutes, minutes > 0 {
                let hours = Int((Double(minutes) / 60).rounded())
                return hours < 1 ? "Under an hour" : "About \(hours) \(hours == 1 ? "hour" : "hours")"
            }
            return switch length {
            case 1: "Under 2 hours"
            case 2: "2 to 10 hours"
            case 3: "10 to 30 hours"
            case 4: "30 to 50 hours"
            case 5: "Over 50 hours"
            default: nil
            }
        }
    }

    struct Page: Decodable {
        struct Entry: Decodable {
            struct Developer: Decodable { let name: String }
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
            let developers: [Developer]?
            let length: Int?
            let length_minutes: Int?
            let description: String?

            var details: Details {
                Details(id: id, original: alttitle, developers: (developers ?? []).map(\.name), released: released,
                        minutes: length_minutes, length: length, description: description.flatMap(VNDBArtwork.plainText))
            }

            var match: Match? {
                guard VNDBArtwork.validID(id), let image,
                      image.sexual == 0, image.violence == 0, (image.votecount ?? 0) > 0,
                      let url = VNDBArtwork.imageURL(image.url) else { return nil }
                let thumbnail = image.thumbnail.flatMap(VNDBArtwork.imageURL) ?? url
                let english = titles.first { $0.lang == "en" }?.title ?? title
                let original = alttitle ?? title
                return Match(id: id, title: english, original: original == english ? nil : original,
                             released: released, thumbnail: thumbnail, cover: url, details: details)
            }
        }

        let results: [Entry]
        let more: Bool
    }

    /// A description without VNDB's formatting codes. Spoilers go with everything in them, and
    /// an unclosed one takes the rest of the text. "[From …]" credits stay.
    static func plainText(_ text: String) -> String? {
        let code = /\[(\/?)(b|i|u|s|url|spoiler|quote|raw|code)(?:=[^\]]*)?\]/.ignoresCase()
        var result = ""
        var spoilers = 0
        var position = text.startIndex
        for match in text.matches(of: code) {
            if spoilers == 0 { result += text[position..<match.range.lowerBound] }
            position = match.range.upperBound
            if match.output.2.lowercased() == "spoiler" {
                spoilers = max(0, spoilers + (match.output.1.isEmpty ? 1 : -1))
            }
        }
        if spoilers == 0 { result += text[position...] }
        result = result.replacing(/\n{3,}/, with: "\n\n").trimmingCharacters(in: .whitespacesAndNewlines)
        return result.isEmpty ? nil : String(result.prefix(10_240))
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

    private static let fields = "title,alttitle,titles.lang,titles.title,released,image.url,image.thumbnail,image.sexual,image.violence,image.votecount,developers.name,length,length_minutes,description"

    /// The details of an entry chosen before Shiori kept them. Only when the player asks.
    @MainActor
    static func details(id: String) async throws -> Details {
        #if DEBUG && os(iOS)
        if ScreenshotLibrary.isOn, let match = ScreenshotLibrary.coverChoices().first(where: { $0.id == id }) { return match.details }
        #endif
        guard validID(id) else { throw URLError(.badURL) }
        let result: Page = try await VNDBClient.query("vn", filters: ["id", "=", id], fields: fields, page: 1, results: 1)
        guard let entry = result.results.first, entry.id == id else { throw URLError(.resourceUnavailable) }
        return entry.details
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
            fields: fields, page: page, results: 15, sort: id == nil ? "searchrank" : "id")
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
