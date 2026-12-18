import Foundation

/// Le geste « ajuster » de VoiceOver sur un champ de série (balayage vers le haut ou le bas) : le pas −/+ du clavier, sans
/// l'ouvrir. Sur le champ que le clavier édite, c'est la touche elle-même, pour que le tampon suive.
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
        // Déjà à zéro, un pas vers le bas ne change rien.
        guard input.text != before else { return }
        haptics.light()
        await save(value, to: field)
    }
}
