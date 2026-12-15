// This Source Code Form is subject to the terms of the Mozilla Public License, v. 2.0.
// If a copy of the MPL was not distributed with this file, You can obtain one at
// https://mozilla.org/MPL/2.0/.

import Compression
import Foundation
import zlib

/// Unpacks a .zip into a folder. Handles stored and deflated entries (what every common
/// zip tool writes), including ZIP64 sizes, streaming each entry so large archives
/// (multi-gigabyte .rpa patches) never sit in memory.
enum ZipExtractor {
    enum Error: Swift.Error, LocalizedError {
        case notZip
        case corrupt
        case encrypted
        case unsupportedMethod(UInt16)
        case unsafePath(String)

        var errorDescription: String? {
            switch self {
            case .notZip: "That file isn't a zip archive."
            case .corrupt: "The zip archive is damaged."
            case .encrypted: "Password-protected zip archives aren't supported."
            case let .unsupportedMethod(method): "The zip uses a compression method Shiori can't read (\(method))."
            case let .unsafePath(path): "The zip contains an invalid path: \(path)."
            }
        }
    }

    struct Entry {
        var path: String
        var method: UInt16
        var flags: UInt16
        var crc: UInt32
        var fileType: UInt32
        var compressedSize: UInt64
        var uncompressedSize: UInt64
        var localHeaderOffset: UInt64
        var isDirectory: Bool { path.hasSuffix("/") }
    }

    /// How far an extraction has got: bytes written of the total, and the file being written.
    typealias Progress = (_ written: UInt64, _ total: UInt64, _ file: String) -> Void

    /// Extracts every entry under `destination`. Returns the number of files written.
    @discardableResult
    static func extract(_ archive: URL, to destination: URL,
                        checkGameSize: ((UInt64) throws -> Void)? = nil, progress: Progress? = nil) throws -> Int {
        let data = try Data(contentsOf: archive, options: .alwaysMapped)
        let entries = try centralDirectory(data, game: checkGameSize != nil)
        let fm = FileManager.default
        var written = 0
        let total = try entries.reduce(UInt64(0)) {
            let (sum, overflow) = $0.addingReportingOverflow($1.uncompressedSize)
            guard !overflow else { throw Error.corrupt }
            return sum
        }
        if let checkGameSize {
            try checkGameSize(total)
            // A whole game has a single file tree. Reject links and ambiguous names
            // before writing, including aliases on case-insensitive file systems.
            var seen = Set<String>()
            for entry in entries {
                let parts = entry.path.split(separator: "/")
                guard entry.fileType == 0 || entry.fileType == (entry.isDirectory ? 0o040000 : 0o100000),
                      !entry.path.contains("\0"), !parts.contains(".."), !entry.path.hasPrefix("/"),
                      !parts.isEmpty, seen.insert(parts.filter { $0 != "." }.joined(separator: "/").lowercased()).inserted
                else { throw Error.unsafePath(entry.path) }
            }
        }
        var done: UInt64 = 0
        for entry in entries {
            try Task.checkCancellation()
            let target = try safeURL(entry.path, under: destination)
            // Skip Finder metadata directories too. An empty sibling would hide a wrapped game.
            if entry.path.hasPrefix("__MACOSX/") || (entry.path as NSString).lastPathComponent == ".DS_Store" { continue }
            if entry.isDirectory {
                try fm.createDirectory(at: target, withIntermediateDirectories: true)
                continue
            }
            guard entry.flags & 1 == 0 else { throw Error.encrypted }
            try fm.createDirectory(at: target.deletingLastPathComponent(), withIntermediateDirectories: true)
            let base = done
            try write(entry, from: data, to: target) { progress?(base + $0, total, entry.path) }
            done += entry.uncompressedSize
            progress?(done, total, entry.path)
            written += 1
        }
        return written
    }

    private static func safeURL(_ path: String, under root: URL) throws -> URL {
        let parts = path.split(separator: "/").map(String.init)
        guard !path.hasPrefix("/"), !parts.contains(".."), !parts.isEmpty else { throw Error.unsafePath(path) }
        return parts.reduce(root) { $0.appendingPathComponent($1) }
    }

    // MARK: - Reading

    private static func centralDirectory(_ data: Data, game: Bool) throws -> [Entry] {
        guard let eocd = findSignature(0x0605_4B50, in: data, minimumSize: 22) else { throw Error.notZip }
        var count = UInt64(try data.le16(eocd + 10))
        var directoryOffset = UInt64(try data.le32(eocd + 16))

        // ZIP64: the classic record holds 0xFFFF / 0xFFFFFFFF and a locator points further back.
        if count == 0xFFFF || directoryOffset == 0xFFFF_FFFF, eocd >= 20,
           try data.le32(eocd - 20) == 0x0706_4B50
        {
            let record = try int(data.le64(eocd - 20 + 8))
            guard record <= data.count - 56, try data.le32(record) == 0x0606_4B50 else { throw Error.corrupt }
            count = try data.le64(record + 32)
            directoryOffset = try data.le64(record + 48)
        }

        guard count <= UInt64(data.count / 46), !game || count <= 100_000 else { throw Error.corrupt }
        var entries: [Entry] = []
        var offset = try int(directoryOffset)
        for _ in 0 ..< count {
            try Task.checkCancellation()
            guard try data.le32(offset) == 0x0201_4B50 else { throw Error.corrupt }
            let flags = try data.le16(offset + 8)
            let method = try data.le16(offset + 10)
            var compressed = UInt64(try data.le32(offset + 20))
            var uncompressed = UInt64(try data.le32(offset + 24))
            let nameLength = Int(try data.le16(offset + 28))
            let extraLength = Int(try data.le16(offset + 30))
            let commentLength = Int(try data.le16(offset + 32))
            var localOffset = UInt64(try data.le32(offset + 42))
            guard !game || nameLength <= 1024 else { throw Error.corrupt }
            let nameData = try data.slice(offset + 46, nameLength)
            // Bit 11 marks UTF-8 names; older tools used CP437, which is ASCII for patch files.
            let name = String(decoding: nameData, as: UTF8.self)

            // ZIP64 extended information: only the fields that overflowed are present, in order.
            var extra = offset + 46 + nameLength
            let extraEnd = extra + extraLength
            while extra + 4 <= extraEnd {
                let id = try data.le16(extra)
                let size = Int(try data.le16(extra + 2))
                if id == 0x0001 {
                    var field = extra + 4
                    if uncompressed == 0xFFFF_FFFF { uncompressed = try data.le64(field); field += 8 }
                    if compressed == 0xFFFF_FFFF { compressed = try data.le64(field); field += 8 }
                    if localOffset == 0xFFFF_FFFF { localOffset = try data.le64(field) }
                }
                extra += 4 + size
            }

            // Sizes and offsets past the end of the archive can only be damage.
            guard compressed <= UInt64(data.count), localOffset < UInt64(data.count) else { throw Error.corrupt }
            entries.append(Entry(path: name.replacingOccurrences(of: "\\", with: "/"), method: method, flags: flags,
                                 crc: try data.le32(offset + 16), fileType: (try data.le32(offset + 38) >> 16) & 0o170000,
                                 compressedSize: compressed, uncompressedSize: uncompressed, localHeaderOffset: localOffset))
            offset = extraEnd + commentLength
        }
        return entries
    }

    /// Writes one entry, reporting the bytes written so far every few megabytes.
    private static func write(_ entry: Entry, from data: Data, to url: URL, progress: (UInt64) -> Void) throws {
        let local = try int(entry.localHeaderOffset)
        guard try data.le32(local) == 0x0403_4B50 else { throw Error.corrupt }
        let start = local + 30 + Int(try data.le16(local + 26)) + Int(try data.le16(local + 28))
        let payload = try data.slice(start, try int(entry.compressedSize))

        FileManager.default.createFile(atPath: url.path, contents: nil)
        let handle = try FileHandle(forWritingTo: url)
        defer { try? handle.close() }

        var size: UInt64 = 0
        var checksum: uLong = 0
        func append(_ bytes: Data) throws {
            try Task.checkCancellation()
            size += UInt64(bytes.count)
            guard size <= entry.uncompressedSize else { throw Error.corrupt }
            checksum = bytes.withUnsafeBytes { crc32(checksum, $0.bindMemory(to: UInt8.self).baseAddress, uInt($0.count)) }
            try handle.write(contentsOf: bytes)
            progress(size)
        }
        switch entry.method {
        case 0:
            let step = 8 << 20
            var offset = 0
            while offset < payload.count {
                let end = min(offset + step, payload.count)
                try append(payload[(payload.startIndex + offset) ..< (payload.startIndex + end)])
                offset = end
            }
        case 8:
            try inflate(payload, append: append)
        default:
            throw Error.unsupportedMethod(entry.method)
        }
        guard size == entry.uncompressedSize, checksum == entry.crc else { throw Error.corrupt }
    }

    /// Streams raw DEFLATE (Compression's ZLIB) into the file, 1 MiB at a time.
    private static func inflate(_ input: Data, append: (Data) throws -> Void) throws {
        guard !input.isEmpty else { return }
        let bufferSize = 1 << 20
        let destination = UnsafeMutablePointer<UInt8>.allocate(capacity: bufferSize)
        defer { destination.deallocate() }
        let streamPointer = UnsafeMutablePointer<compression_stream>.allocate(capacity: 1)
        defer { streamPointer.deallocate() }
        guard compression_stream_init(streamPointer, COMPRESSION_STREAM_DECODE, COMPRESSION_ZLIB) == COMPRESSION_STATUS_OK else {
            throw Error.corrupt
        }
        defer { compression_stream_destroy(streamPointer) }

        try input.withUnsafeBytes { (source: UnsafeRawBufferPointer) in
            streamPointer.pointee.src_ptr = source.bindMemory(to: UInt8.self).baseAddress!
            streamPointer.pointee.src_size = source.count
            while true {
                streamPointer.pointee.dst_ptr = destination
                streamPointer.pointee.dst_size = bufferSize
                let status = compression_stream_process(streamPointer, Int32(COMPRESSION_STREAM_FINALIZE.rawValue))
                let produced = bufferSize - streamPointer.pointee.dst_size
                if produced > 0 {
                    try append(Data(bytes: destination, count: produced))
                }
                switch status {
                case COMPRESSION_STATUS_END: return
                case COMPRESSION_STATUS_OK: continue
                default: throw Error.corrupt
                }
            }
        }
    }

    /// A size or offset from the archive as an Int, or `corrupt` when it doesn't fit.
    private static func int(_ value: UInt64) throws -> Int {
        guard let result = Int(exactly: value) else { throw Error.corrupt }
        return result
    }

    private static func findSignature(_ signature: UInt32, in data: Data, minimumSize: Int) -> Int? {
        guard data.count >= minimumSize else { return nil }
        let lowest = max(0, data.count - minimumSize - 0xFFFF)
        for offset in stride(from: data.count - minimumSize, through: lowest, by: -1)
            where (try? data.le32(offset)) == signature
        {
            return offset
        }
        return nil
    }
}

private extension Data {
    func slice(_ offset: Int, _ count: Int) throws -> Data {
        guard offset >= 0, count >= 0, offset <= self.count, count <= self.count - offset else { throw ZipExtractor.Error.corrupt }
        return self[(startIndex + offset) ..< (startIndex + offset + count)]
    }

    func le16(_ offset: Int) throws -> UInt16 {
        try slice(offset, 2).reversed().reduce(0) { $0 << 8 | UInt16($1) }
    }

    func le32(_ offset: Int) throws -> UInt32 {
        try slice(offset, 4).reversed().reduce(0) { $0 << 8 | UInt32($1) }
    }

    func le64(_ offset: Int) throws -> UInt64 {
        try slice(offset, 8).reversed().reduce(0) { $0 << 8 | UInt64($1) }
    }
}
