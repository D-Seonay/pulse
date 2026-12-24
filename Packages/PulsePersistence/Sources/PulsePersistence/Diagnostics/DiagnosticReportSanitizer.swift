import Foundation

/// Removes from a MetricKit report the free-text fields an exception can carry: the composed message of an Objective-C
/// exception (`composedMessage`) and its arguments (`arguments`), which can repeat a value from the app. The rest (call
/// stacks, version, device, durations, system termination reason, message template) is kept as is.
public enum DiagnosticReportSanitizer {
    /// The keys removed everywhere in the report, at any depth.
    static let removedKeys: Set<String> = ["composedMessage", "arguments"]

    /// The cleaned report, as sorted, indented JSON to be readable once shared; `nil` if it is not a JSON object.
    public static func sanitized(_ json: Data) -> Data? {
        // swiftlint:disable:next silent_try - un rapport illisible rend nil, contrat de clean(json:)
        guard let root = (try? JSONSerialization.jsonObject(with: json)) as? [String: Any] else { return nil }
        // swiftlint:disable:next silent_try - un rapport illisible rend nil, contrat de clean(json:)
        return try? JSONSerialization.data(withJSONObject: clean(root), options: [.prettyPrinted, .sortedKeys])
    }

    private static func clean(_ value: Any) -> Any {
        if let object = value as? [String: Any] {
            var kept: [String: Any] = [:]
            for (key, child) in object where !removedKeys.contains(key) {
                kept[key] = clean(child)
            }
            return kept
        }
        if let list = value as? [Any] {
            return list.map(clean)
        }
        return value
    }
}
