import Foundation

/// Rows imported from Apple Health go through iCloud, the cache does not: two devices that import the same sample before
/// syncing make two rows with the same Apple Health identifier. Only one is kept per identifier.
enum HealthImportDuplicates {
    /// The row kept per identifier (the first according to `isPreferred`) and the others, to delete. A row without an identifier
    /// is neither kept nor a duplicate.
    static func split<Row>(_ rows: [Row], uuid: (Row) -> String?,
                           isPreferred: (Row, Row) -> Bool) -> (kept: [String: Row], duplicates: [Row]) {
        var kept = [String: Row]()
        var duplicates = [Row]()
        for row in rows.sorted(by: isPreferred) {
            guard let key = uuid(row) else { continue }
            if kept[key] == nil { kept[key] = row } else { duplicates.append(row) }
        }
        return (kept, duplicates)
    }
}
