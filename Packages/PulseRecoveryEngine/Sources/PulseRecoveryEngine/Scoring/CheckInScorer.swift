import PulseDomain

/// Score de check-in pondéré sommeil 40 / douleur 35 / motivation 25, arrondi à l'entier (`RecoveryScore`).
public enum CheckInScorer {
    public static func score(_ answers: CheckInAnswers) -> Double {
        RecoveryScore.rounded(normalized(answers.sleep) * 0.40 + normalized(answers.pain) * 0.35
            + normalized(answers.motivation) * 0.25)
    }

    private static func normalized(_ answer: Int) -> Double {
        Double(min(4, max(0, answer))) * 25
    }
}
