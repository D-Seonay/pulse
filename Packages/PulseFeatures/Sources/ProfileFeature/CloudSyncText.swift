import Foundation
import PulseDomain

/// The iCloud sync sentences in « Mes données » and on the Profile page: when it last succeeded, or what blocks it and what to
/// do, in plain words.
public enum CloudSyncText {
    /// « Synchronisé il y a 3 min. », or the error and what to do, followed by the last success; `nil` when there is nothing to say:
    /// no iCloud on this device, or no account (the account sentence already says so).
    public static func status(_ status: CloudSyncStatus?, account: CloudAccountStatus?, now: Date) -> String? {
        guard let status, account != .noAccount, account != .restricted else { return nil }
        guard let problem = status.lastError else {
            guard let lastSuccess = status.lastSuccess else {
                return String(localized: "Synchronisation iCloud en attente.", bundle: .module)
            }
            return String(localized: "Synchronisé \(elapsed(since: lastSuccess, now: now)).", bundle: .module)
        }
        guard let lastSuccess = status.lastSuccess else { return advice(for: problem) }
        let since = String(localized: "Dernière synchronisation réussie \(elapsed(since: lastSuccess, now: now)).", bundle: .module)
        return "\(advice(for: problem)) \(since)"
    }

    /// On the Profile page, under « Mes données »: only when sync has been failing for more than 24 h.
    public static func durableWarning(_ status: CloudSyncStatus?, now: Date) -> String? {
        guard let status, status.isDurableError(at: now) else { return nil }
        return String(localized: "La synchronisation iCloud échoue depuis plus d'un jour", bundle: .module)
    }

    /// What blocks, and what to do.
    public static func advice(for problem: CloudSyncProblem) -> String {
        switch problem {
        case .quotaExceeded: String(localized: """
            Stockage iCloud plein : tes dernières données ne sont plus sauvegardées. \
            Libère de l'espace dans Réglages > ton nom > iCloud.
            """, bundle: .module)
        case .noAccount: String(localized: """
            iCloud est indisponible : vérifie que tu es connecté à ton compte dans Réglages. \
            Tes données restent sur ce téléphone en attendant.
            """, bundle: .module)
        case .network: String(localized: """
            iCloud est injoignable pour l'instant : la synchronisation reprendra toute seule quand le réseau reviendra.
            """, bundle: .module)
        case .busy: String(localized: "iCloud est occupé pour l'instant. La synchronisation reprendra d'elle-même.", bundle: .module)
        case .partialFailure: String(localized: """
            Une partie de tes données n'est pas passée dans iCloud. Pulse réessaie tout seul ; \
            si ça dure, vérifie l'espace libre de ton stockage iCloud.
            """, bundle: .module)
        case .other: String(localized: """
            La synchronisation iCloud a échoué. Pulse réessaie tout seul ; \
            si ça dure plus d'un jour, redémarre l'iPhone ou vérifie iCloud dans Réglages.
            """, bundle: .module)
        }
    }

    /// « à l'instant », « il y a 3 min », « il y a 2 h », « il y a 4 jours ». A date in the future (clock set back) counts
    /// as « à l'instant ».
    static func elapsed(since date: Date, now: Date) -> String {
        let seconds = max(0, now.timeIntervalSince(date))
        switch seconds {
        case ..<60:
            return String(localized: "à l'instant", bundle: .module)
        case ..<3_600:
            return String(localized: "il y a \(Int(seconds / 60)) min", bundle: .module)
        case ..<86_400:
            return String(localized: "il y a \(Int(seconds / 3_600)) h", bundle: .module)
        default:
            let days = Int(seconds / 86_400)
            return days == 1 ? String(localized: "il y a 1 jour", bundle: .module)
                : String(localized: "il y a \(days) jours", bundle: .module)
        }
    }
}
