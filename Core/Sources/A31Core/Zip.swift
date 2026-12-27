import Foundation

/// Kleiner ZIP-Schreiber und -Leser ohne Komprimierung (Fotos sind schon JPEG).
/// Eine Sicherung lässt sich damit auch am Computer öffnen, wenn man sie in `.zip` umbenennt.
enum Zip {
    struct Entry {
        var name: String
        var offset: UInt64
        var size: Int
        var crc: UInt32
    }

    static let maxSize = UInt64(UInt32.max) - 1

    private static let table: [UInt32] = (0..<256).map { i in
        (0..<8).reduce(UInt32(i)) { c, _ in c & 1 == 1 ? 0xEDB8_8320 ^ (c >> 1) : c >> 1 }
    }

    static func crc32(_ data: Data) -> UInt32 {
        var c: UInt32 = 0xFFFF_FFFF
        data.withUnsafeBytes { (raw: UnsafeRawBufferPointer) in
            for b in raw { c = table[Int((c ^ UInt32(b)) & 0xFF)] ^ (c >> 8) }
        }
        return c ^ 0xFFFF_FFFF
    }

    final class Writer {
        private let out: FileHandle
        private var at: UInt64 = 0
        private var entries: [Entry] = []

        init(url: URL) throws {
            try Data().write(to: url)
            out = try FileHandle(forWritingTo: url)
        }

        private func write(_ d: Data) throws {
            try out.write(contentsOf: d)
            at += UInt64(d.count)
        }

        func add(_ name: String, _ data: Data) throws {
            guard at + UInt64(data.count) + 1024 < maxSize, entries.count < 65_000 else { throw BackupError.tooLarge }
            let e = Entry(name: name, offset: at, size: data.count, crc: crc32(data))
            var h = Data()
            h.put32(0x0403_4B50)
            h.putCommon(e)
            h.append(Data(name.utf8))
            try write(h)
            try write(data)
            entries.append(e)
        }

        func finish() throws {
            let start = at
            for e in entries {
                var h = Data()
                h.put32(0x0201_4B50)
                h.put16(20)
                h.putCommon(e)
                h.put16(0) // Kommentar
                h.put16(0) // Teil
                h.put16(0)
                h.put32(0)
                h.put32(UInt32(e.offset))
                h.append(Data(e.name.utf8))
                try write(h)
            }
            var end = Data()
            end.put32(0x0605_4B50)
            end.put16(0)
            end.put16(0)
            end.put16(UInt16(entries.count))
            end.put16(UInt16(entries.count))
            end.put32(UInt32(at - start))
            end.put32(UInt32(start))
            end.put16(0)
            try write(end)
            try out.close()
        }
    }

    /// Liest nur, was `Writer` schreibt; alles andere gilt als beschädigt. Jede Länge wird geprüft.
    final class Reader {
        private let file: FileHandle
        private let size: UInt64
        private(set) var entries: [String: Entry] = [:]

        init(url: URL) throws {
            file = try FileHandle(forReadingFrom: url)
            size = try file.seekToEnd()
            guard size >= 22, size < maxSize else { throw BackupError.notABackup }
            let end = try bytes(at: size - 22, 22)
            guard end.get32(0) == 0x0605_4B50 else { throw BackupError.notABackup }
            let count = Int(end.get16(10))
            let length = UInt64(end.get32(12))
            let start = UInt64(end.get32(16))
            guard start + length + 22 == size else { throw BackupError.damaged }
            let dir = try bytes(at: start, Int(length))
            var p = 0
            for _ in 0..<count {
                guard p + 46 <= dir.count, dir.get32(p) == 0x0201_4B50, dir.get16(p + 10) == 0 else { throw BackupError.damaged }
                let n = Int(dir.get16(p + 28))
                let skip = Int(dir.get16(p + 30)) + Int(dir.get16(p + 32))
                guard p + 46 + n + skip <= dir.count, let name = String(data: dir.subdata(in: p + 46..<p + 46 + n), encoding: .utf8) else { throw BackupError.damaged }
                entries[name] = Entry(name: name, offset: UInt64(dir.get32(p + 42)), size: Int(dir.get32(p + 24)), crc: dir.get32(p + 16))
                p += 46 + n + skip
            }
        }

        deinit { try? file.close() }

        private func bytes(at offset: UInt64, _ count: Int) throws -> Data {
            guard count >= 0, offset + UInt64(count) <= size else { throw BackupError.damaged }
            if count == 0 { return Data() }
            try file.seek(toOffset: offset)
            guard let d = try file.read(upToCount: count), d.count == count else { throw BackupError.damaged }
            return d
        }

        func data(_ name: String) throws -> Data? {
            guard let e = entries[name] else { return nil }
            let h = try bytes(at: e.offset, 30)
            guard h.get32(0) == 0x0403_4B50 else { throw BackupError.damaged }
            let d = try bytes(at: e.offset + 30 + UInt64(h.get16(26)) + UInt64(h.get16(28)), e.size)
            guard crc32(d) == e.crc else { throw BackupError.damaged }
            return d
        }
    }
}

private extension Data {
    mutating func put16(_ v: UInt16) { append(contentsOf: [UInt8(v & 0xFF), UInt8(v >> 8)]) }
    mutating func put32(_ v: UInt32) { put16(UInt16(v & 0xFFFF)); put16(UInt16(v >> 16)) }
    /// Felder, die im Datei- und im Verzeichniskopf gleich sind
    mutating func putCommon(_ e: Zip.Entry) {
        put16(20)
        put16(0x0800) // Namen in UTF-8
        put16(0) // ohne Komprimierung
        put16(0)
        put16(0x21) // 01.01.1980
        put32(e.crc)
        put32(UInt32(e.size))
        put32(UInt32(e.size))
        put16(UInt16(e.name.utf8.count))
        put16(0)
    }
    func get16(_ i: Int) -> UInt16 { UInt16(self[startIndex + i]) | UInt16(self[startIndex + i + 1]) << 8 }
    func get32(_ i: Int) -> UInt32 { UInt32(get16(i)) | UInt32(get16(i + 2)) << 16 }
}
