import Foundation

public enum HevyImportError: Error, Equatable {
    /// The file does not have the header of a Hevy export.
    case notHevyExport
    /// A date on line `line` of the file could not be read.
    case invalidDate(line: Int)
    /// Line `line` of the file is malformed: number of fields different from the header, unreadable or negative number, quote
    /// never closed (the line where the record starts).
    case invalidRow(line: Int)
    /// The file contains no set.
    case empty
}

/// Reads the CSV export of the Hevy app sessions.
public enum HevyCSV {
    public static let header = [
        "title", "start_time", "end_time", "description", "exercise_title", "superset_id", "exercise_notes", "set_index",
        "set_type", "weight_kg", "reps", "distance_km", "duration_seconds", "rpe"
    ]

    /// The header must contain all the columns of `header`, in any order; extra columns are ignored. An empty numeric field is
    /// `nil`; an unreadable or negative field, like a line of a different length than the header, makes the read fail.
    /// Decimals are written with a point or a comma; `reps`, `set_index`, `superset_id` and `duration_seconds` are integers.
    public static func rows(from data: Data, calendar: Calendar) throws -> [HevyRow] {
        guard let text = String(data: data, encoding: .utf8) else { throw HevyImportError.notHevyExport }
        let parsed = CSVReader.parse(text)
        if let line = parsed.unterminatedQuoteLine { throw HevyImportError.invalidRow(line: line) }
        let records = parsed.records
        guard let headerRecord = records.first else { throw HevyImportError.empty }
        let columns = Columns(headerRecord.fields)
        guard columns.isComplete else { throw HevyImportError.notHevyExport }
        guard records.count > 1 else { throw HevyImportError.empty }
        return try records.dropFirst().map { record in
            guard record.fields.count == headerRecord.fields.count else { throw HevyImportError.invalidRow(line: record.line) }
            return try row(RecordFields(record: record, columns: columns), calendar: calendar)
        }
    }

    private static func row(_ fields: RecordFields, calendar: Calendar) throws -> HevyRow {
        guard let startedAt = HevyDate.parse(fields.text("start_time"), calendar: calendar),
              let endedAt = HevyDate.parse(fields.text("end_time"), calendar: calendar)
        else { throw HevyImportError.invalidDate(line: fields.record.line) }
        return HevyRow(
            title: fields.text("title"), startedAt: startedAt, endedAt: endedAt, description: fields.optionalText("description"),
            exerciseTitle: fields.text("exercise_title"), supersetID: try fields.integer("superset_id"),
            exerciseNotes: fields.optionalText("exercise_notes"), setIndex: try fields.integer("set_index") ?? 0,
            setType: fields.text("set_type"), weightKg: try fields.decimal("weight_kg"), reps: try fields.integer("reps"),
            distanceKm: try fields.decimal("distance_km"), durationSeconds: try fields.integer("duration_seconds"),
            rpe: try fields.decimal("rpe"))
    }

    /// The fields of a record, read by column name.
    private struct RecordFields {
        let record: CSVReader.Record
        let columns: Columns

        func text(_ name: String) -> String {
            columns.value(name, in: record.fields)
        }

        func optionalText(_ name: String) -> String? {
            let value = text(name)
            return value.isEmpty ? nil : value
        }

        /// A positive or zero integer; `nil` if the field is empty.
        func integer(_ name: String) throws -> Int? {
            let value = text(name).trimmingCharacters(in: .whitespaces)
            if value.isEmpty { return nil }
            guard value.allSatisfy({ $0.isASCII && $0.isNumber }), let number = Int(value) else {
                throw HevyImportError.invalidRow(line: record.line)
            }
            return number
        }

        /// A positive or zero decimal, with a point or a comma; `nil` if the field is empty.
        func decimal(_ name: String) throws -> Double? {
            let value = text(name).trimmingCharacters(in: .whitespaces).replacingOccurrences(of: ",", with: ".")
            if value.isEmpty { return nil }
            guard value.allSatisfy({ ($0.isASCII && $0.isNumber) || $0 == "." }), let number = Double(value) else {
                throw HevyImportError.invalidRow(line: record.line)
            }
            return number
        }
    }

    private struct Columns {
        private let indices: [String: Int]

        init(_ names: [String]) {
            indices = Dictionary(names.enumerated().map { ($1.trimmingCharacters(in: .whitespaces), $0) },
                                 uniquingKeysWith: { first, _ in first })
        }

        var isComplete: Bool {
            HevyCSV.header.allSatisfy { indices[$0] != nil }
        }

        /// The field of column `name`, as is; empty if the column does not exist.
        func value(_ name: String, in fields: [String]) -> String {
            guard let index = indices[name], fields.indices.contains(index) else { return "" }
            return fields[index]
        }
    }
}
