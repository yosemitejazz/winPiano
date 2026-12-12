import Foundation

// A selectable instrument inside a SoundFont (.sf2) or DLS bank.
public struct Preset: Identifiable {
    public let id: Int
    public let title: String
    public let name: String
    public let msb: Int
    public let lsb: Int
    public let program: Int
}

// Reads the preset list straight from the file, since AVAudioUnitSampler cannot enumerate them.
public enum BankReader {
    private struct Raw {
        let name: String
        let msb: Int
        let lsb: Int
        let program: Int
        let label: String
        let sortKey: Int
    }

    public static func presets(in url: URL) -> [Preset] {
        guard let data = try? Data(contentsOf: url, options: .mappedIfSafe), data.count > 12 else { return [] }
        let raw = url.pathExtension.lowercased() == "dls" ? readDLS(data) : readSF2(data)
        let sorted = raw.sorted { ($0.sortKey, $0.program) < ($1.sortKey, $1.program) }
        let manyBanks = Set(sorted.map { $0.sortKey }).count > 1
        var out: [Preset] = []
        for (i, r) in sorted.enumerated() {
            let title: String
            if manyBanks {
                title = "[" + r.label + ":" + String(r.program) + "] " + r.name
            } else {
                title = String(r.program + 1) + ". " + r.name
            }
            out.append(Preset(id: i, title: title, name: r.name, msb: r.msb, lsb: r.lsb, program: r.program))
        }
        return out
    }

    // MARK: byte helpers

    private static func u16(_ d: Data, _ o: Int) -> Int {
        if o < 0 || o + 2 > d.count { return 0 }
        return Int(d[o]) | (Int(d[o + 1]) << 8)
    }

    private static func u32(_ d: Data, _ o: Int) -> Int {
        if o < 0 || o + 4 > d.count { return 0 }
        return Int(d[o]) | (Int(d[o + 1]) << 8) | (Int(d[o + 2]) << 16) | (Int(d[o + 3]) << 24)
    }

    private static func tag(_ d: Data, _ o: Int) -> String {
        if o < 0 || o + 4 > d.count { return "" }
        return String(bytes: [d[o], d[o + 1], d[o + 2], d[o + 3]], encoding: .isoLatin1) ?? ""
    }

    private static func text(_ d: Data, _ o: Int, _ maxLen: Int) -> String {
        var bytes: [UInt8] = []
        var i = o
        while i < o + maxLen && i < d.count && d[i] != 0 {
            bytes.append(d[i])
            i += 1
        }
        let s = String(bytes: bytes, encoding: .isoLatin1) ?? ""
        return s.trimmingCharacters(in: .whitespaces)
    }

    // MARK: SoundFont 2 (RIFF sfbk, preset headers live in pdta/phdr)

    private static func readSF2(_ d: Data) -> [Raw] {
        guard tag(d, 0) == "RIFF", tag(d, 8) == "sfbk" else { return [] }
        var pos = 12
        while pos + 12 <= d.count {
            let id = tag(d, pos)
            let size = u32(d, pos + 4)
            if id == "LIST" && tag(d, pos + 8) == "pdta" {
                let end = min(d.count, pos + 8 + size)
                var p = pos + 12
                while p + 8 <= end {
                    let cid = tag(d, p)
                    let csize = u32(d, p + 4)
                    if cid == "phdr" {
                        var out: [Raw] = []
                        let count = csize / 38
                        var r = p + 8
                        var n = 0
                        while n < count - 1 {
                            let name = text(d, r, 20)
                            let program = u16(d, r + 20)
                            let bank = u16(d, r + 22)
                            let msb: Int
                            let lsb: Int
                            if bank == 0 {
                                msb = 0x79
                                lsb = 0
                            } else if bank == 128 {
                                msb = 0x78
                                lsb = 0
                            } else {
                                msb = bank & 0x7F
                                lsb = 0
                            }
                            let label = bank == 128 ? "Drums" : String(bank)
                            out.append(Raw(name: name.isEmpty ? "Preset " + String(program) : name, msb: msb, lsb: lsb, program: program & 0x7F, label: label, sortKey: bank))
                            r += 38
                            n += 1
                        }
                        return out
                    }
                    p += 8 + csize + (csize & 1)
                }
            }
            pos += 8 + size + (size & 1)
        }
        return []
    }

    // MARK: DLS (RIFF DLS, instruments live in lins/ins with insh header and INFO/INAM name)

    private static func readDLS(_ d: Data) -> [Raw] {
        guard tag(d, 0) == "RIFF", tag(d, 8) == "DLS " else { return [] }
        var out: [Raw] = []
        var pos = 12
        while pos + 12 <= d.count {
            let id = tag(d, pos)
            let size = u32(d, pos + 4)
            if id == "LIST" && tag(d, pos + 8) == "lins" {
                let end = min(d.count, pos + 8 + size)
                var p = pos + 12
                while p + 12 <= end {
                    let cid = tag(d, p)
                    let csize = u32(d, p + 4)
                    if cid == "LIST" && tag(d, p + 8) == "ins " {
                        if let raw = readDLSInstrument(d, from: p + 12, to: min(end, p + 8 + csize)) {
                            out.append(raw)
                        }
                    }
                    p += 8 + csize + (csize & 1)
                }
            }
            pos += 8 + size + (size & 1)
        }
        return out
    }

    private static func readDLSInstrument(_ d: Data, from start: Int, to end: Int) -> Raw? {
        var bankValue = 0
        var program = 0
        var name = ""
        var haveHeader = false
        var q = start
        while q + 8 <= end {
            let sid = tag(d, q)
            let ssize = u32(d, q + 4)
            if sid == "insh" {
                bankValue = u32(d, q + 12)
                program = u32(d, q + 16) & 0x7F
                haveHeader = true
            } else if sid == "LIST" && tag(d, q + 8) == "INFO" {
                var n = q + 12
                let nend = min(end, q + 8 + ssize)
                while n + 8 <= nend {
                    let nsize = u32(d, n + 4)
                    if tag(d, n) == "INAM" { name = text(d, n + 8, nsize) }
                    n += 8 + nsize + (nsize & 1)
                }
            }
            q += 8 + ssize + (ssize & 1)
        }
        if !haveHeader { return nil }
        let drum = ((bankValue >> 31) & 1) == 1
        let m = (bankValue >> 8) & 0x7F
        let l = bankValue & 0x7F
        let msb = drum ? 0x78 : (m == 0 ? 0x79 : m)
        let label = drum ? "Drums" : (l == 0 ? String(m) : String(m) + "." + String(l))
        let key = (drum ? 100000 : 0) + m * 128 + l
        if name.isEmpty { name = "Program " + String(program + 1) }
        return Raw(name: name, msb: msb, lsb: l, program: program, label: label, sortKey: key)
    }
}
