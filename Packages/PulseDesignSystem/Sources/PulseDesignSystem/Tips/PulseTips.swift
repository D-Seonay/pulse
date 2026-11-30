import Foundation
import SwiftUI
import TipKit

/// Les astuces des gestes cachés (issue #100) : TipKit les montre une fois, au bon moment. Chaque feature déclare ses astuces
/// et leurs règles ; l'app configure TipKit une seule fois au lancement et remet toutes les astuces en jeu depuis les Paramètres.
@MainActor
public enum PulseTips {
    /// Vrai une fois TipKit configuré par l'app. Avant, et dans les tests des packages, les dons et les invalidations ne
    /// touchent pas TipKit.
    public private(set) static var isConfigured = false

    /// Une seule fois, au lancement de l'app. Une astuce nouvelle par jour au plus, sur toute l'app : aucune ne s'empile sur une
    /// autre. `hidesAll` les coupe toutes, pour que les tests d'interface ne tombent pas sur une astuce inattendue. Si
    /// « Revoir les astuces » a été touché au lancement d'avant, le magasin de TipKit repart de zéro avant la configuration.
    public static func configure(hidesAll: Bool, defaults: UserDefaults = .standard) {
        if TipsResetFlag(defaults: defaults).consume() {
            // Le magasin illisible ou absent n'empêche pas la suite : les astuces repartent de ce qu'il en reste.
            try? Tips.resetDatastore()
        }
        if hidesAll { Tips.hideAllTipsForTesting() }
        do {
            try Tips.configure([.displayFrequency(.daily)])
            isConfigured = true
        } catch {
            // Déjà configuré, ou magasin illisible : l'app marche sans astuces.
        }
    }

    /// « Revoir les astuces » : chaque astuce fermée ou déjà vue redevient éligible tout de suite, sans relancer l'app. Elle
    /// revient quand ses règles sont de nouveau remplies. `resetEligibility()` ne dit pas s'il remet à zéro le compteur de
    /// `MaxDisplayCount` : au lancement suivant, le magasin repart aussi de zéro (`TipsResetFlag`).
    public static func review(_ tips: [any Tip], defaults: UserDefaults = .standard) async {
        TipsResetFlag(defaults: defaults).request()
        for tip in tips {
            await tip.resetEligibility()
        }
    }

    /// Le geste que l'astuce explique vient d'être fait : elle ne se montre plus, et se ferme si elle est à l'écran.
    public static func actionPerformed(_ tip: some Tip) {
        guard isConfigured else { return }
        tip.invalidate(reason: .actionPerformed)
    }

    /// Un événement des règles d'une astuce, compté par TipKit.
    public static func donate(_ event: Tips.Event<Tips.EmptyDonation>) {
        guard isConfigured else { return }
        Task { await event.donate() }
    }
}

/// La remise à zéro du magasin de TipKit demandée par « Revoir les astuces », faite au lancement suivant, avant
/// `Tips.configure`. Un drapeau dans `UserDefaults`, effacé dès qu'il est lu.
struct TipsResetFlag {
    static let key = "pulse.tips.resetPending"
    let defaults: UserDefaults

    /// Vrai quand une remise à zéro attend le prochain lancement.
    var isPending: Bool {
        defaults.bool(forKey: Self.key)
    }

    /// « Revoir les astuces » vient d'être touché.
    func request() {
        defaults.set(true, forKey: Self.key)
    }

    /// Au lancement : vrai s'il faut remettre le magasin à zéro, une seule fois.
    func consume() -> Bool {
        guard isPending else { return false }
        defaults.removeObject(forKey: Self.key)
        return true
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

/// Les astuces d'un écran et leur place : la première éligible du groupe, une seule par ouverture (`TipSlot`). Avec
/// `.ordered`, une astuce attend que celles d'avant soient vues ; avec `.firstAvailable`, la première éligible passe. L'écran
/// qui la tient peut lire l'astuce montrée (pour animer la place qu'elle prend) et rouvrir la place (`reset()`).
@MainActor
@Observable
public final class PulseTipPlace {
    @ObservationIgnored private let priority: TipGroup.Priority
    @ObservationIgnored private let makeTips: () -> [any Tip]
    private var group: TipGroup
    private var slot = TipSlot()

    public init(_ priority: TipGroup.Priority = .ordered, @Tips.GroupBuilder tips: @escaping () -> [any Tip]) {
        self.priority = priority
        makeTips = tips
        group = TipGroup(priority, tips)
    }

    /// L'astuce à montrer maintenant, ou `nil`.
    public var tip: (any Tip)? {
        guard let tip = group.currentTip, slot.allows(tip.id) else { return nil }
        return tip
    }

    /// L'identifiant de l'astuce montrée : la valeur à suivre pour animer son arrivée.
    public var tipID: String? {
        tip?.id
    }

    /// Une nouvelle ouverture de l'écran (un onglet qui redevient visible, des astuces remises en jeu) : la place est libre et
    /// le groupe relit ses astuces.
    public func reset() {
        slot = TipSlot()
        group = TipGroup(priority, makeTips)
    }

    func claim(_ id: String) {
        slot.claim(id)
    }
}

/// L'astuce d'un écran, posée dans le flux de la page (`PulseTipPlace`). Sans astuce à montrer, elle ne prend aucune place.
public struct PulseTipView: View {
    @State private var place: PulseTipPlace

    /// Une place propre à la vue, pour la durée de l'écran.
    public init(_ priority: TipGroup.Priority = .ordered, @Tips.GroupBuilder tips: @escaping () -> [any Tip]) {
        _place = State(initialValue: PulseTipPlace(priority, tips: tips))
    }

    /// La place que tient l'écran, qui lit l'astuce montrée ou rouvre la place.
    public init(place: PulseTipPlace) {
        _place = State(initialValue: place)
    }

    public var body: some View {
        if let tip = place.tip {
            TipView(tip)
                .tipBackground(PulsePalette.surface)
                .tint(PulsePalette.text)
                .onAppear { place.claim(tip.id) }
        }
    }
}
