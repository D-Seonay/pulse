import SwiftUI
import TipKit

/// Les astuces des gestes cachés (issue #100) : TipKit les montre une fois, au bon moment. Chaque feature déclare ses astuces
/// et leurs règles ; l'app configure TipKit une seule fois au lancement et remet toutes les astuces en jeu depuis les Paramètres.
public enum PulseTips {
    /// Une seule fois, au lancement de l'app. Une astuce nouvelle par jour au plus, sur toute l'app : aucune ne s'empile sur une
    /// autre. `hidesAll` les coupe toutes, pour que les tests d'interface ne tombent pas sur une astuce inattendue.
    @MainActor
    public static func configure(hidesAll: Bool) {
        if hidesAll { Tips.hideAllTipsForTesting() }
        do {
            try Tips.configure([.displayFrequency(.daily)])
        } catch {
            // Déjà configuré, ou magasin illisible : l'app marche sans astuces.
        }
    }

    /// « Revoir les astuces » : chaque astuce fermée ou déjà vue redevient éligible, sans relancer l'app. Elle revient quand
    /// ses règles sont de nouveau remplies.
    public static func review(_ tips: [any Tip]) async {
        for tip in tips {
            await tip.resetEligibility()
        }
    }
}

/// La place d'une astuce sur un écran : au plus une par ouverture. La première astuce montrée la garde jusqu'à la fermeture
/// de l'écran, même une fois fermée : une autre attend la prochaine ouverture.
public struct TipSlot: Equatable, Sendable {
    private var shownID: String?

    public init() {}

    /// Vrai quand l'astuce `id` peut se montrer : la place est libre, ou c'est déjà la sienne.
    public func allows(_ id: String) -> Bool {
        shownID == nil || shownID == id
    }

    /// L'astuce `id` vient de se montrer : la place est à elle pour cette ouverture.
    public mutating func claim(_ id: String) {
        if shownID == nil { shownID = id }
    }
}

/// L'astuce d'un écran, posée dans le flux de la page : la première éligible du groupe, une seule par ouverture de l'écran
/// (`TipSlot`). Avec `.ordered`, une astuce attend que celles d'avant soient vues ; avec `.firstAvailable`, la première éligible
/// passe.
public struct PulseTipView: View {
    @State private var group: TipGroup
    @State private var slot = TipSlot()

    public init(_ priority: TipGroup.Priority = .ordered, @Tips.GroupBuilder tips: () -> [any Tip]) {
        _group = State(initialValue: TipGroup(priority, tips))
    }

    public var body: some View {
        if let tip = group.currentTip, slot.allows(tip.id) {
            TipView(tip)
                .tipBackground(PulsePalette.surface)
                .tint(PulsePalette.text)
                .onAppear { slot.claim(tip.id) }
        }
    }
}
