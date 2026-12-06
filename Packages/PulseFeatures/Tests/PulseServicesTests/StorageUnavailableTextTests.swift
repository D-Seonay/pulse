import PulseLocaleTesting
import PulseServices
import Testing

/// Les refus d'une action d'arrière-plan quand le magasin ne s'est pas ouvert (#216), dits dans les deux langues.
struct StorageUnavailableTextTests {
    @Test func theRefusalIsSaidInFrench() {
        #expect(StorageUnavailableText.shortcutReply
            == "Pulse n'a pas pu ouvrir son stockage : rien n'a été lu ni enregistré. Ouvre l'app pour en savoir plus.")
        #expect(StorageUnavailableText.noticeTitle(.supplementIntake) == "Prise non enregistrée")
        #expect(StorageUnavailableText.noticeTitle(.checkIn) == "Check-in non enregistré")
        #expect(StorageUnavailableText.noticeBody == "Pulse n'a pas pu ouvrir son stockage. Ouvre l'app, puis recommence.")
    }

    @Test func theRefusalIsSaidInEnglish() {
        AppLanguage.inEnglish {
            #expect(StorageUnavailableText.shortcutReply
                == "Pulse couldn't open its storage: nothing was read or saved. Open the app to find out more.")
            #expect(StorageUnavailableText.noticeTitle(.supplementIntake) == "Intake not saved")
            #expect(StorageUnavailableText.noticeTitle(.checkIn) == "Check-in not saved")
            #expect(StorageUnavailableText.noticeBody == "Pulse couldn't open its storage. Open the app, then try again.")
        }
    }
}
