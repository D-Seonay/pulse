import PulseDomain

/// Check-in score weighted sleep 40 / pain 35 / motivation 25, rounded to an integer (`RecoveryScore`).
public enum CheckInScorer {
    public static func score(_ answers: CheckInAnswers) -> Double {
        RecoveryScore.rounded(normalized(answers.sleep) * 0.40 + normalized(answers.pain) * 0.35
            + normalized(answers.motivation) * 0.25)
    }

    private static func normalized(_ answer: Int) -> Double {
        Double(min(4, max(0, answer))) * 25
    }
}
