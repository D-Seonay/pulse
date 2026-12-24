import Foundation
import Observation
import PhotosFeature
import PulseDomain
import PulseServices
import SupplementsFeature

/// The state of the end-of-session recap (spec M4 §17): the recap read from the service, the overall RPE pre-set to the
/// average of the set RPEs, the rating, and the two exits « Enregistrer » and « Enregistrer sans évaluer l'effort ». An
/// error leaves the recap open: you can retry. The first time, saving goes through the Apple Health explanation screen,
/// then the system request (spec M4 §19.5).
@MainActor
@Observable
public final class RecapModel {
    public private(set) var recap: SessionRecap?
    /// From 1 to 10; pre-set to `suggestedRPE` when the recap loads.
    public var rpe: Int
    public var note = ""
    public private(set) var errorMessage: String?
    public private(set) var isSaving = false
    /// What Pulse can write to Apple Health, read with the recap.
    public private(set) var healthAccess: HealthWriteAccess = .unavailable
    /// The Apple Health explanation screen is open: the session is saved after it.
    public private(set) var isExplainingHealth = false
    /// The supplements « autour de la séance » to check off (spec M5 §10); `nil` for an after-the-fact session.
    public let supplements: SupplementsModel?
    /// The Photos section: the live session model, so that photos taken during the session are there; `nil` without a photos
    /// service and for an after-the-fact entry.
    public let photos: SessionPhotosModel?
    /// True once the session is saved when the rule asks for a rating: the view then calls `requestReview`.
    public private(set) var shouldRequestReview = false

    /// The same scale as the correction of a saved session.
    public static let rpeRange = RoutineRules.overallRPE
    /// The RPE before the recap, which suggests it, is read.
    private static let initialRPE = 7

    @ObservationIgnored private let service: ActiveSessionService
    @ObservationIgnored private let reviewPrompt: ReviewPrompt?
    @ObservationIgnored private let endedAt: Date
    /// A session entered after the fact: it had no Live Activity, and does not count for its tip.
    @ObservationIgnored private let isPastEntry: Bool
    @ObservationIgnored private var isSaved = false
    /// The RPE to save once the explanation screen is passed.
    @ObservationIgnored private var pendingRPE: Int?

    /// `reviewPrompt`: the rating request after saving; `nil` to never make one (after-the-fact entry, tests).
    public init(service: ActiveSessionService, endedAt: Date, supplements: SupplementsModel? = nil,
                photos: SessionPhotosModel? = nil, reviewPrompt: ReviewPrompt? = nil, isPastEntry: Bool = false) {
        self.service = service
        self.reviewPrompt = reviewPrompt
        self.endedAt = endedAt
        self.isPastEntry = isPastEntry
        self.supplements = supplements
        self.photos = photos
        rpe = Self.initialRPE
    }

    /// The load sentence for the chosen RPE: « Charge de la séance : 55 min × 7 = 385. » and the ratio after the session.
    public var loadSentence: String {
        recap?.loadSentence(rpe: rpe) ?? ""
    }

    /// « 7 · dur »: the RPE and its label, from « très facile » to « maximal ».
    public var effortText: String {
        "\(rpe) · \(Self.effortWord(rpe))"
    }

    /// « 7 sur 10, dur », for VoiceOver.
    public var effortSpokenText: String {
        Self.effortSpoken(rpe)
    }

    /// « 7 sur 10, dur »: one box of the effort scale, for VoiceOver.
    nonisolated static func effortSpoken(_ rpe: Int) -> String {
        String(localized: "\(rpe) sur 10, \(effortWord(rpe))", bundle: .module)
    }

    /// Reads the recap, and sets the RPE to its suggested value. A failure shows and is retried by the same call.
    public func load() async {
        do {
            let recap = try await service.recap(endedAt: endedAt)
            self.recap = recap
            rpe = recap.suggestedRPE
            healthAccess = await service.healthAccess()
            errorMessage = nil
            await supplements?.load()
        } catch {
            errorMessage = String(localized: "Pulse n'a pas pu préparer le récap de la séance.", bundle: .module)
        }
    }

    /// « Enregistrer »: the session with the chosen RPE and the rating. True when it is saved (or already was); false on an
    /// error, which the recap shows and which a new call retries without a duplicate, or when the Apple Health explanation
    /// screen opens first.
    public func save() async -> Bool {
        await finishOrExplain(overallRPE: rpe)
    }

    /// « Enregistrer sans évaluer l'effort »: the session with the pre-set RPE, not the slider's, and the rating already entered.
    public func later() async -> Bool {
        await finishOrExplain(overallRPE: recap?.suggestedRPE ?? Self.initialRPE)
    }

    /// « Continuer » of the explanation screen: the system request, then the save, written to Apple Health if allowed. True
    /// when the session is saved.
    public func continueAfterHealthExplanation() async -> Bool {
        guard let overallRPE = pendingRPE else { return false }
        isExplainingHealth = false
        pendingRPE = nil
        healthAccess = await service.requestHealthAccess()
        return await finish(overallRPE: overallRPE)
    }

    /// The explanation screen closes without « Continuer »: nothing is saved, the recap stays open.
    public func cancelHealthExplanation() {
        isExplainingHealth = false
        pendingRPE = nil
    }

    private func finishOrExplain(overallRPE: Int) async -> Bool {
        guard !isSaved, healthAccess == .notDetermined else { return await finish(overallRPE: overallRPE) }
        pendingRPE = overallRPE
        isExplainingHealth = true
        return false
    }

    private func finish(overallRPE: Int) async -> Bool {
        if isSaved { return true }
        guard !isSaving else { return false }
        isSaving = true
        defer { isSaving = false }
        do {
            let saved = try await service.finish(overallRPE: overallRPE, note: note, endedAt: endedAt)
            isSaved = true
            // All the ends through the recap come here, once: the session counts for the Live Activity tip (#100).
            LiveSessionTips.sessionSaved(saved, isPastEntry: isPastEntry)
            errorMessage = nil
            await claimReview()
            return true
        } catch {
            errorMessage = String(localized: "Pulse n'a pas pu enregistrer la séance. Elle est gardée : tu peux réessayer.",
                                  bundle: .module)
            return false
        }
    }
}

extension RecapModel {
    /// Once the session is written: the 5th finished session at least, or a record beaten, and no request yet for this
    /// version (`ReviewRequestRule`).
    private func claimReview() async {
        guard let reviewPrompt, let recap else { return }
        let service = service
        shouldRequestReview = await reviewPrompt.claim(hasNewRecord: !recap.beatenRecords.isEmpty) {
            await service.completedSessionCount()
        }
    }

    /// The label of an overall RPE: 1 « très facile », 10 « maximal ».
    nonisolated static func effortWord(_ rpe: Int) -> String {
        switch rpe {
        case ..<2: String(localized: "très facile", bundle: .module)
        case 2...3: String(localized: "facile", bundle: .module)
        case 4...5: String(localized: "modéré", bundle: .module)
        case 6: String(localized: "soutenu", bundle: .module)
        case 7: String(localized: "dur", bundle: .module)
        case 8: String(localized: "très dur", bundle: .module)
        case 9: String(localized: "presque maximal", bundle: .module)
        default: String(localized: "maximal", bundle: .module)
        }
    }
}
