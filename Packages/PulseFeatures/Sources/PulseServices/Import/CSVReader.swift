/// CSV reader (RFC 4180): quoted fields with `""`, commas and line breaks inside fields, `\n`, `\r\n` or `\r` line endings,
/// UTF-8 BOM ignored, empty lines ignored.
enum CSVReader {
    struct Record: Equatable {
        /// Number (from 1) of the file line where the record starts.
        let line: Int
        let fields: [String]
    }

    struct Parsed: Equatable {
        let records: [Record]
        /// Line where the record starts whose quote is never closed; `nil` if the text is well formed.
        let unterminatedQuoteLine: Int?
    }

    static func records(_ text: String) -> [[String]] {
        parse(text).records.map(\.fields)
    }

    static func parse(_ text: String) -> Parsed {
        var parser = Parser()
        let scalars = Array(text.unicodeScalars.drop { $0 == "\u{FEFF}" })
        var index = 0
        while index < scalars.count {
            index += parser.consume(scalars[index], next: index + 1 < scalars.count ? scalars[index + 1] : nil)
        }
        return parser.finish()
    }

    private struct Parser {
        private var records: [Record] = []
        private var fields: [String] = []
        private var field = String.UnicodeScalarView()
        private var inQuotes = false
        private var line = 1
        private var recordLine = 1

        /// Reads one character; returns the number of characters consumed (2 when `next` is absorbed).
        mutating func consume(_ scalar: Unicode.Scalar, next: Unicode.Scalar?) -> Int {
            if inQuotes {
                return consumeQuoted(scalar, next: next)
            }
            switch scalar {
            case "\"" where field.isEmpty:
                inQuotes = true
            case ",":
                endField()
            case "\r" where next == "\n":
                endRecord()
                return 2
            case "\r", "\n":
                endRecord()
            default:
                field.append(scalar)
            }
            return 1
        }

        mutating func finish() -> Parsed {
            let unterminatedLine = inQuotes ? recordLine : nil
            endRecord()
            return Parsed(records: records, unterminatedQuoteLine: unterminatedLine)
        }

        private mutating func consumeQuoted(_ scalar: Unicode.Scalar, next: Unicode.Scalar?) -> Int {
            switch scalar {
            case "\"" where next == "\"":
                field.append("\"")
                return 2
            case "\"":
                inQuotes = false
            case "\n":
                line += 1
                field.append(scalar)
            default:
                field.append(scalar)
            }
            return 1
        }

        private mutating func endField() {
            fields.append(String(field))
            field = String.UnicodeScalarView()
        }

        private mutating func endRecord() {
            endField()
            if fields != [""] {
                records.append(Record(line: recordLine, fields: fields))
            }
            fields = []
            line += 1
            recordLine = line
        }
    }
}
