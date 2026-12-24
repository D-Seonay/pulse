import Foundation

/// The track of a run in GPX 1.1 format, to open it in Strava, Garmin Connect or any other tool. Pure computation: nothing is
/// sent anywhere, the caller writes the text to a file that the user shares if they want to.
///
/// Each point carries its position, its timestamp (UTC) and its altitude when known. Pulse does not keep heart rate point by
/// point (only the session average): the file therefore has no heart rate extension.
public enum RunGPX {
    /// The application that produced the file, in the `creator` attribute.
    public static let creator = "Pulse"

    /// The complete GPX document of a run. `name` names the run; `startedAt` dates the file (`metadata` tag). An empty track gives
    /// an empty segment, always valid.
    public static func document(points: [RunTrackPoint], name: String, startedAt: Date) -> String {
        let title = escaped(name)
        var lines = [
            #"<?xml version="1.0" encoding="UTF-8"?>"#,
            #"<gpx version="1.1" creator="\#(creator)" xmlns="http://www.topografix.com/GPX/1/1" "#
                + #"xmlns:xsi="http://www.w3.org/2001/XMLSchema-instance" "#
                + #"xsi:schemaLocation="http://www.topografix.com/GPX/1/1 http://www.topografix.com/GPX/1/1/gpx.xsd">"#,
            "  <metadata>",
            "    <name>\(title)</name>",
            "    <time>\(timestamp(startedAt))</time>",
            "  </metadata>",
            "  <trk>",
            "    <name>\(title)</name>",
            "    <type>running</type>",
            "    <trkseg>"
        ]
        lines.reserveCapacity(lines.count + points.count + 4)
        for point in points {
            lines.append("      " + trackPoint(point))
        }
        lines += ["    </trkseg>", "  </trk>", "</gpx>", ""]
        return lines.joined(separator: "\n")
    }

    /// The largest longitude written with 7 decimals, below the excluded bound of 180.
    static let maxLongitude = 179.9999999

    /// A `trkpt` on one line: the altitude (`ele`) comes before the time (`time`), in the order the schema requires.
    static func trackPoint(_ point: RunTrackPoint) -> String {
        // The schema bounds latitude to [-90, 90] and longitude to [-180, 180[: 179.99999996 rounded would write 180.0000000.
        let latitude = String(format: "%.7f", min(max(point.latitude, -90), 90))
        let longitude = String(format: "%.7f", min(max(point.longitude, -180), maxLongitude))
        var children = ""
        if let altitude = point.altitude, altitude.isFinite {
            children += "<ele>\(String(format: "%.1f", altitude))</ele>"
        }
        children += "<time>\(timestamp(point.timestamp))</time>"
        return #"<trkpt lat="\#(latitude)" lon="\#(longitude)">\#(children)</trkpt>"#
    }

    /// « 2026-11-25T06:30:00Z »: ISO 8601 in UTC, as the format expects.
    static func timestamp(_ date: Date) -> String {
        date.formatted(Date.ISO8601FormatStyle(timeZone: .gmt))
    }

    /// The text made safe in an XML element or attribute.
    static func escaped(_ text: String) -> String {
        var result = ""
        result.reserveCapacity(text.count)
        for character in text {
            switch character {
            case "&": result += "&amp;"
            case "<": result += "&lt;"
            case ">": result += "&gt;"
            case "\"": result += "&quot;"
            case "'": result += "&apos;"
            // Control characters become spaces; U+FFFE and U+FFFF, forbidden in XML 1.0, are dropped.
            case _ where character.unicodeScalars.allSatisfy({ $0.value < 0x20 }): result += " "
            case _ where character.unicodeScalars.contains(where: { $0.value == 0xFFFE || $0.value == 0xFFFF }): continue
            default: result.append(character)
            }
        }
        return result
    }
}
