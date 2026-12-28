import Foundation

/// The link of a shared program: `v1.` then the JSON of `SharedProgram`, compressed with raw DEFLATE (RFC 1951) and
/// written in base64url (RFC 4648 §5) without padding. It is what follows `#` in the address (design §5.1).
///
/// The site reads the same links in `site/src/lib/shared-program/read.ts`. The two readers give the same outcome for
/// every link an app can write. They differ on a few links only a hand can write: this one keeps the first of two
/// identical keys (the site keeps the last), accepts a comma before a closing bracket and bytes after the end of the
/// compressed data, and refuses a JSON nested deeper than 512 levels or holding a number too large for a `Double`.
public enum SharedProgramLink {
    /// The version of the format this reader knows: the `1` of `v1.<data>`.
    static let formatVersion: [UInt8] = [UInt8(ascii: "1")]
    private static let byteOrderMark: [UInt8] = [0xEF, 0xBB, 0xBF]

    /// Reads what follows `#` in the address of a shared program. Never throws and never traps: whatever the text, it ends
    /// in one of the three outcomes.
    public static func read(fragment: String) -> SharedProgramReading {
        let characters = fragment.utf8
        guard characters.first == UInt8(ascii: "v") else { return .unreadable }
        let digits = characters.dropFirst().prefix { (UInt8(ascii: "0")...UInt8(ascii: "9")).contains($0) }
        guard !digits.isEmpty, characters.dropFirst(1 + digits.count).first == UInt8(ascii: ".") else { return .unreadable }
        // The version is a number: zeros before it do not count. It is decided before anything else, the length included.
        let version = Array(digits.drop { $0 == UInt8(ascii: "0") })
        guard !version.isEmpty else { return .unreadable }
        guard version == formatVersion else { return .newer }
        guard characters.count <= SharedProgramLimits.fragmentLength else { return .unreadable }
        guard let deflated = bytes(ofBase64URL: characters.dropFirst(2 + digits.count)),
              let json = inflated(deflated),
              let content = parsed(json),
              let program = try? SharedProgramParser.program(from: content)
        else { return .unreadable }
        return .program(program)
    }

    /// The link of `program`: `v1.<data>`. Nil when it cannot be written, which no program made of finite numbers causes.
    /// The limits are not checked here: reading the link back says whether another Pulse will take it.
    public static func fragment(for program: SharedProgram) -> String? {
        let content = SharedProgramWriter.json(for: program)
        guard JSONSerialization.isValidJSONObject(content),
              let json = try? JSONSerialization.data(withJSONObject: content, options: [.sortedKeys, .withoutEscapingSlashes]),
              let deflated = try? (json as NSData).compressed(using: .zlib) as Data
        else { return nil }
        let data = deflated.base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
        return "v1." + data
    }

    /// A name as the app may show it: on one line, without direction overrides, trimmed, cut at
    /// `SharedProgramLimits.nameLength` Unicode scalars, then trimmed again at its end.
    ///
    /// The site cuts at the same place (`cleanName` in `program.ts`), so both show the same name: a scalar is never cut in
    /// two, but an emoji made of several joined scalars can be. Every other format character stays, the zero-width joiner
    /// of an emoji among them.
    public static func cleanName(_ name: String) -> String {
        var scalars = name.unicodeScalars.map { isKeptOutOfNames($0) ? " " : $0 }
        scalars.removeFirst(scalars.prefix(while: isTrimmed).count)
        scalars.removeLast(scalars.reversed().prefix(while: isTrimmed).count)
        scalars.removeLast(max(0, scalars.count - SharedProgramLimits.nameLength))
        scalars.removeLast(scalars.reversed().prefix(while: isTrimmed).count)
        var cleaned = String.UnicodeScalarView()
        cleaned.append(contentsOf: scalars)
        return String(cleaned)
    }

    // MARK: - Names

    /// Controls, line and paragraph separators, and the direction marks that could reorder the text around a name.
    private static func isKeptOutOfNames(_ scalar: Unicode.Scalar) -> Bool {
        switch scalar.value {
        case 0x2028...0x2029, 0x202A...0x202E, 0x2066...0x2069: true
        default: scalar.properties.generalCategory == .control
        }
    }

    /// What JavaScript's `trim` removes once the line breaks are gone: the space separators, the no-break space among
    /// them, and U+FEFF.
    private static func isTrimmed(_ scalar: Unicode.Scalar) -> Bool {
        scalar.value == 0xFEFF || scalar.properties.generalCategory == .spaceSeparator
    }

    // MARK: - Data

    /// The bytes written in base64url without padding, or nil when the text is something else.
    private static func bytes(ofBase64URL text: Substring.UTF8View) -> Data? {
        // Four characters make three bytes: one character left over makes none.
        guard text.count % 4 != 1 else { return nil }
        var standard: [UInt8] = []
        standard.reserveCapacity(text.count + 3)
        for character in text {
            switch character {
            case UInt8(ascii: "A")...UInt8(ascii: "Z"), UInt8(ascii: "a")...UInt8(ascii: "z"), UInt8(ascii: "0")...UInt8(ascii: "9"):
                standard.append(character)
            case UInt8(ascii: "-"): standard.append(UInt8(ascii: "+"))
            case UInt8(ascii: "_"): standard.append(UInt8(ascii: "/"))
            default: return nil
            }
        }
        standard.append(contentsOf: repeatElement(UInt8(ascii: "="), count: (4 - standard.count % 4) % 4))
        return Data(base64Encoded: Data(standard))
    }

    /// The inflated bytes, or nil when the data is not raw DEFLATE or inflates to more than the JSON may weigh.
    /// The fragment is at most 8,000 characters and DEFLATE gives back at most 1,032 times what it reads: no more than
    /// about 6 MB is ever inflated before the size is checked.
    private static func inflated(_ deflated: Data) -> Data? {
        guard !deflated.isEmpty, let inflated = try? (deflated as NSData).decompressed(using: .zlib) as Data,
              inflated.count <= SharedProgramLimits.jsonBytes
        else { return nil }
        return inflated
    }

    /// The JSON the bytes hold, when they are strict UTF-8.
    private static func parsed(_ bytes: Data) -> Any? {
        // One byte order mark is accepted, as browsers do. Foundation would guess UTF-16 or UTF-32 from zero bytes, which
        // JSON never holds in UTF-8: without them, what it parses is the text that was validated.
        let json = bytes.starts(with: byteOrderMark) ? bytes.dropFirst(byteOrderMark.count) : bytes
        guard !json.starts(with: byteOrderMark), !json.contains(0), String(validating: json, as: UTF8.self) != nil else { return nil }
        return try? JSONSerialization.jsonObject(with: Data(json))
    }
}
