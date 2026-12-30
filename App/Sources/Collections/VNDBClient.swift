// This Source Code Form is subject to the terms of the Mozilla Public License, v. 2.0.
// If a copy of the MPL was not distributed with this file, You can obtain one at
// https://mozilla.org/MPL/2.0/.

import Foundation

/// Kana requests from Steam collections and user-initiated searches share a rate
/// limit. Keep private search terms out of URLs, logs and persistent caches.
@MainActor
enum VNDBClient {
    private static let endpoint = URL(string: "https://api.vndb.org/kana")!
    private static var nextRequest = ContinuousClock.now

    enum Failure: LocalizedError {
        case status(Int)
        var errorDescription: String? {
            switch self {
            case .status(429): "VNDB is limiting requests. Please try again in a few minutes."
            case let .status(code): "VNDB couldn’t complete the request (\(code))."
            }
        }
    }

    nonisolated static let session: URLSession = {
        let config = URLSessionConfiguration.ephemeral
        config.httpShouldSetCookies = false
        config.urlCache = nil
        config.timeoutIntervalForRequest = 30
        return URLSession(configuration: config, delegate: NoRedirects(), delegateQueue: nil)
    }()

    private final class NoRedirects: NSObject, URLSessionTaskDelegate {
        func urlSession(_ session: URLSession, task: URLSessionTask,
                        willPerformHTTPRedirection response: HTTPURLResponse, newRequest request: URLRequest,
                        completionHandler: @escaping @Sendable (URLRequest?) -> Void) {
            completionHandler(nil)
        }
    }

    static func query<T: Decodable>(_ path: String, filters: [Any], fields: String,
                                    page: Int, results: Int = 100, sort: String = "id") async throws -> T {
        #if DEBUG
        if ScreenshotLibrary.isOn { throw URLError(.notConnectedToInternet) }
        #endif
        var request = URLRequest(url: endpoint.appendingPathComponent(path))
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONSerialization.data(withJSONObject: [
            "filters": filters, "fields": fields, "results": results, "page": page, "sort": sort,
        ] as [String: Any])
        while nextRequest > .now {
            // Fail fast during a rate-limit cooldown instead of showing a long spinner.
            if nextRequest > .now + .seconds(1) { throw Failure.status(429) }
            try await Task.sleep(until: nextRequest, clock: .continuous)
        }
        try Task.checkCancellation()
        nextRequest = .now + .seconds(1)
        let (data, response) = try await session.data(for: request)
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        if status == 429 { nextRequest = .now + .seconds(60) }
        guard status == 200 else { throw Failure.status(status) }
        return try JSONDecoder().decode(T.self, from: data)
    }
}
