import Foundation

/// The VoiceOver « ajuster » gesture on a set field (swipe up or down): the keypad −/+ step, without opening it. On the field the
/// keypad is editing, it is the key itself, so the buffer follows.
extension LiveSessionModel {
    public func adjust(_ field: KeypadField, up: Bool) async {
        if focus == field {
            await keypadKey(up ? .plus : .minus)
            return
        }
        guard let exercise = session.exercises.first(where: { $0.id == field.exercise }),
              let set = exercise.sets.first(where: { $0.id == field.set }) else { return }
        var input = KeypadInput(field: field.kind, increment: exercise.incrementKg)
        input.start(with: Self.value(of: field.kind, in: set))
        let before = input.text
        let value = input.apply(up ? .plus : .minus)
        // Already at zero, a step down changes nothing.
        guard input.text != before else { return }
        haptics.light()
        await save(value, to: field)
    }
}
