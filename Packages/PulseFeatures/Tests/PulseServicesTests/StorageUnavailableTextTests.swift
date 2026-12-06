import PulseLocaleTesting
import PulseServices
import Testing

/// Les refus d'une action d'arrière-plan quand le magasin ne s'est pas ouvert (#216), dits dans les deux langues.
struct StorageUnavailableTextTests {
    @Test func theRefusalIsSaidInFrench() {
        #expect(StorageUnavailableText.shortcutReply
            == "Pulse n'a pas pu ouvrir son stockage : rien n'a été lu ni enregistré. Ferme puis rouvre Pulse, puis recommence.")
        #expect(StorageUnavailableText.noticeTitle(.supplementIntake) == "Prise non enregistrée")
        #expect(StorageUnavailableText.noticeTitle(.checkIn) == "Check-in non enregistré")
        #expect(StorageUnavailableText.noticeBody == "Pulse n'a pas pu ouvrir son stockage. Ferme puis rouvre Pulse, puis recommence.")
    }

    @Test func theRefusalIsSaidInEnglish() {
        AppLanguage.inEnglish {
            #expect(StorageUnavailableText.shortcutReply
                == "Pulse couldn't open its storage: nothing was read or saved. Close and reopen Pulse, then try again.")
            #expect(StorageUnavailableText.noticeTitle(.supplementIntake) == "Intake not saved")
            #expect(StorageUnavailableText.noticeTitle(.checkIn) == "Check-in not saved")
            #expect(StorageUnavailableText.noticeBody == "Pulse couldn't open its storage. Close and reopen Pulse, then try again.")
        }
    }
}
