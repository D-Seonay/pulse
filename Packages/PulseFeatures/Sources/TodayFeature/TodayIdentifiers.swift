import PulseServices

/// Les identifiants d'accessibilité des éléments que les tests d'interface lisent.
public enum TodayIdentifiers {
    public static let score = "today.score"
    public static let sessionTitle = "today.session.title"
    public static let sessionStart = "today.session.start"
    public static let pauseTitle = "today.pause.title"
    public static let pauseResume = "today.pause.resume"
    public static let sessionStartWithoutCheckIn = "today.session.startWithoutCheckIn"
    public static let runStart = "today.run.start"
    public static let runPace = "today.run.pace"
    public static let sessionOrigin = "today.session.origin"
    public static let sessionWhy = "today.session.why"
    public static let sessionDone = "today.session.done"
    public static let sessionResume = "today.session.resume"
    public static let createRoutine = "today.session.createRoutine"
    public static let deloadOffer = "today.deload"
    public static let sessionBlockNote = "today.session.block"
    public static let blockEnd = "today.blockEnd"
    public static let blockRelaunch = "today.blockEnd.relaunch"
    public static let blockLater = "today.blockEnd.later"
    public static let deloadAccept = "today.deload.accept"
    public static let deloadDecline = "today.deload.decline"
    public static let catchUpAccept = "today.catchUp.accept"
    public static let catchUpKeep = "today.catchUp.keep"
    public static let weekReview = "today.weekReview"
    public static let weekReviewOpen = "today.weekReview.open"
    public static let weekReviewDismiss = "today.weekReview.dismiss"
    public static let sleepTile = "today.trends.sleep"
    public static let journalCard = "today.journal"
    public static let journalTags = "today.journal.tags"
    public static let journalNote = "today.journal.note"
    public static let journalCarnet = "today.journal.carnet"
    public static let carnetScreen = "carnet.screen"
    public static let carnetImpacts = "carnet.impacts"
    public static let carnetMore = "carnet.more"
    public static let whyEvening = "today.why.evening"
    public static let painReport = "today.pain.report"
    public static let painCard = "today.pain.card"
    public static let painFollowUp = "today.pain.followUp"

    /// « today.pain.answer.healed » : une réponse à la question de suivi d'une douleur.
    public static func painAnswer(_ answer: PainFollowUpAnswer) -> String {
        "today.pain.answer.\(answer)"
    }
}
