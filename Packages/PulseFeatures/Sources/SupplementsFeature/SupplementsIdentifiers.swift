/// The accessibility identifiers of the elements the UI tests read.
public enum SupplementsIdentifiers {
    public static let card = "supplements.card"
    public static let cardTake = "supplements.card.take"
    public static let add = "supplements.add"
    public static let formName = "supplements.form.name"
    public static let formDose = "supplements.form.dose"
    public static let formPerKg = "supplements.form.perKg"
    public static let formRatio = "supplements.form.ratio"
    public static let formPreview = "supplements.form.preview"
    public static let formAddWeight = "supplements.form.addWeight"
    public static let weighInField = "supplements.weighIn.field"
    public static let weighInSave = "supplements.weighIn.save"
    public static let formSave = "supplements.form.save"
    public static let summary = "supplements.summary"
    public static let detailEdit = "supplements.detail.edit"
    public static let detailTake = "supplements.detail.take"
    public static let detailArchive = "supplements.detail.archive"
    public static let detailPastIntake = "supplements.detail.pastIntake"
    public static let pastIntakeDate = "supplements.pastIntake.date"
    public static let pastIntakeSave = "supplements.pastIntake.save"

    /// A supplement's checkmark, by its name.
    public static func check(_ name: String) -> String {
        "supplements.check.\(name)"
    }

    /// « Désarchiver » of an archived supplement, by its name.
    public static func unarchive(_ name: String) -> String {
        "supplements.unarchive.\(name)"
    }
}
