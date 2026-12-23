import Foundation
import Observation
import PulseDesignSystem
import PulseDomain
import PulseServices

/// The before / after comparison of a pose: the poses that have at least two dates, the pair of photos (the oldest and the
/// most recent by default), the position of the line of the overlaid scene and the weight trend change between the two
/// dates. The images themselves go through `BodyPhotosModel`, which holds the lock.
@MainActor @Observable
public final class BodyPhotoCompareModel {
    /// The slider step with VoiceOver (swipe up or down): 10%.
    static let step = 0.1

    public private(set) var poses: [BodyPose]
    public private(set) var before: BodyPhoto?
    public private(set) var after: BodyPhoto?
    /// The trend weight on both dates; `nil` without a trend on either date, and the tile is then hidden.
    public private(set) var weightSpan: BodyWeightSpan?
    /// The share of the scene where the before photo is visible, from 0 to 1.
    public var position = 0.5
    /// The two photos without overlay; the view enables it by default with VoiceOver or an accessibility size.
    public var isSideBySide = false
    private var selectedPose: BodyPose

    @ObservationIgnored private let service: BodyPhotoService
    @ObservationIgnored private let photos: [BodyPhoto]
    @ObservationIgnored private let calendar: Calendar

    public init(service: BodyPhotoService, photos: [BodyPhoto], calendar: Calendar) {
        self.service = service
        self.photos = photos
        self.calendar = calendar
        let poses = BodyPhotoTimeline.comparablePoses(photos, calendar: calendar)
        self.poses = poses
        selectedPose = poses.first ?? .front
        resetPair()
    }

    /// The compared pose; changing pose goes back to its default pair. A pose without two dates is ignored.
    public var pose: BodyPose {
        get { selectedPose }
        set {
            guard newValue != selectedPose, poses.contains(newValue) else { return }
            selectedPose = newValue
            resetPair()
        }
    }

    /// The photos of the pose, one per day, most recent first: the dates offered by « Changer les dates ».
    public var candidates: [BodyPhoto] {
        BodyPhotoTimeline.days(photos.filter { $0.pose == selectedPose }, calendar: calendar).compactMap { $0.photos[selectedPose] }
    }

    /// Chooses two dates of the pose, put in order; two photos of the same day are not compared.
    public func choose(before: BodyPhoto, after: BodyPhoto) async {
        guard before.pose == selectedPose, after.pose == selectedPose,
              !calendar.isDate(before.takenAt, inSameDayAs: after.takenAt) else { return }
        let ordered = before.takenAt < after.takenAt ? (before, after) : (after, before)
        self.before = ordered.0
        self.after = ordered.1
        weightSpan = nil
        await refreshWeightChange()
    }

    /// Rereads the weight trend change for the displayed pair; an answer that arrives after a pair change is ignored.
    public func refreshWeightChange() async {
        guard let before, let after else {
            weightSpan = nil
            return
        }
        let span = try? await service.weightSpan(from: before.takenAt, to: after.takenAt)
        guard self.before?.id == before.id, self.after?.id == after.id else { return }
        weightSpan = span ?? nil
    }

    /// In kilos; `nil` without a trend at one of the two dates.
    public var weightChange: Double? { weightSpan?.change }

    /// True with more than two dates: the date tags then open a list of the other dates.
    public var offersOtherDates: Bool { candidates.count > 2 }

    /// The dates a tag can switch to: every date of the pose except the other side's day.
    public func choices(replacingBefore: Bool) -> [BodyPhoto] {
        guard let other = replacingBefore ? after : before else { return candidates }
        return candidates.filter { !calendar.isDate($0.takenAt, inSameDayAs: other.takenAt) }
    }

    /// Puts `photo` in place of the before (or after) photo; the pair is put back in order.
    public func replace(before replacingBefore: Bool, with photo: BodyPhoto) async {
        guard let before, let after else { return }
        await choose(before: replacingBefore ? photo : before, after: replacingBefore ? after : photo)
    }

    public func increment() {
        position = Self.clamped(position + Self.step)
    }

    public func decrement() {
        position = Self.clamped(position - Self.step)
    }

    /// Rounded to the hundredth, clamped to 0…1: ten steps of 10% land exactly on 1.
    static func clamped(_ value: Double) -> Double {
        min(max((value * 100).rounded() / 100, 0), 1)
    }

    // MARK: Texts

    /// « Avant, 1er août · Après, 28 octobre ».
    public var sliderSpokenLabel: String {
        guard let before, let after else { return PhotoText.compareTitle }
        return PhotoText.sliderLabel(before: before.takenAt, after: after.takenAt, calendar: calendar)
    }

    /// « 50 % ».
    public var sliderSpokenValue: String {
        PulseFormat.integer(position * 100, unit: "%")
    }

    /// « 1er août ».
    public var beforeTag: String? {
        before.map { PhotoText.dayMonth($0.takenAt, calendar: calendar) }
    }

    /// « 28 octobre ».
    public var afterTag: String? {
        after.map { PhotoText.dayMonth($0.takenAt, calendar: calendar) }
    }

    /// « 13 semaines d'écart ».
    public var apartText: String? {
        guard let before, let after else { return nil }
        return PhotoText.weeksApart(from: before.takenAt, to: after.takenAt, calendar: calendar)
    }

    /// « 1er août 2026 »: a date offered by a date tag.
    public func dateText(of photo: BodyPhoto) -> String {
        PhotoText.longDate(photo.takenAt, calendar: calendar)
    }

    /// « Photo de face, 1er août 2026 »: a photo of the side-by-side display.
    public func spokenLabel(of photo: BodyPhoto) -> String {
        PhotoText.bodyPhotoLabel(pose: photo.pose, day: photo.takenAt, calendar: calendar)
    }

    /// « −1,4 kg »; `nil` without a change.
    public var weightText: String? {
        weightChange.map(PhotoText.signedKilos)
    }

    /// « 78,8 → 77,2 kg ».
    public var weightSpanText: String? {
        weightSpan.map { PhotoText.weightSpan(before: $0.before, after: $0.after) }
    }

    /// « Poids, tendance, moins 1,4 kilo ».
    public var weightSpoken: String? {
        weightChange.map(PhotoText.weightTrendSpoken)
    }

    private func resetPair() {
        let pair = BodyPhotoTimeline.defaultPair(pose: selectedPose, in: photos, calendar: calendar)
        before = pair?.before
        after = pair?.after
        weightSpan = nil
    }
}
