import PulseDesignSystem
import PulseServices
import SwiftUI

/// « Ton année avec Pulse » : le bilan de l'année en plein écran, page par page (balayer à l'horizontale), toujours sombre comme
/// la séance en direct et le récap. En haut les points de page et la fermeture, en bas le partage de la page affichée. À chaque
/// page, ses morceaux entrent l'un après l'autre et ses chiffres montent, un tic haptique marque le changement et la lumière du
/// fond glisse le long du bord.
public struct YearReviewScreen: View {
    private let model: YearReviewModel
    @State private var page: YearReviewPage = .intro
    @Environment(\.dismiss) private var dismiss

    public init(model: YearReviewModel) {
        self.model = model
    }

    /// Ouvert sur une page donnée (aperçus, rendus).
    init(model: YearReviewModel, page: YearReviewPage) {
        self.model = model
        _page = State(initialValue: page)
    }

    public var body: some View {
        content
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background {
                YearReviewBackground(position: pagePosition)
                    .pulseAnimation(.easeInOut(duration: 1.1), value: pagePosition)
            }
            .sensoryFeedback(.selection, trigger: page)
            .safeAreaInset(edge: .top, spacing: 0) { topBar }
            .safeAreaInset(edge: .bottom, spacing: 0) { bottomBar }
            .preferredColorScheme(.dark)
            .environment(\.colorScheme, .dark)
            .task { if !model.hasLoaded { await model.load() } }
    }

    @ViewBuilder
    private var content: some View {
        if let review = model.review {
            pages(review)
        } else if model.failed {
            VStack(spacing: 0) {
                message(String(localized: "Pulse n'a pas pu lire ton année.", bundle: .module))
                Button(String(localized: "Réessayer", bundle: .module)) { Task { await model.load() } }
                    .buttonStyle(PillButtonStyle())
                    .disabled(model.isLoading)
            }
        } else if model.hasLoaded {
            message(String(localized: "Pas encore assez de séances cette année pour la raconter.", bundle: .module))
        } else {
            ProgressView()
                .accessibilityLabel(String(localized: "Chargement de ton année", bundle: .module))
        }
    }

    @ViewBuilder
    private func pages(_ review: YearReview) -> some View {
        let pages = review.pages
        #if os(iOS)
        TabView(selection: $page) {
            ForEach(Array(pages.enumerated()), id: \.element) { index, item in
                YearReviewPageView(page: item, review: review, calendar: model.calendar)
                    .environment(\.yearRevealActive, item == page)
                    .accessibilityHint(YearReviewText.position(index, of: pages.count))
                    .tag(item)
            }
        }
        .tabViewStyle(.page(indexDisplayMode: .never))
        #else
        YearReviewPageView(page: pages.contains(page) ? page : .intro, review: review, calendar: model.calendar)
            .environment(\.yearRevealActive, true)
        #endif
    }

    /// Où en est la lecture, de 0 (première page) à 1 (dernière) : la lumière du fond suit.
    private var pagePosition: Double {
        guard let pages = model.review?.pages, pages.count > 1, let index = pages.firstIndex(of: page) else { return 0 }
        return Double(index) / Double(pages.count - 1)
    }

    private func message(_ text: String) -> some View {
        Text(text)
            .font(.body)
            .foregroundStyle(PulsePalette.text2)
            .multilineTextAlignment(.center)
            .padding(32)
    }

    private var topBar: some View {
        HStack(alignment: .center) {
            if let review = model.review {
                YearPageDots(count: review.pages.count, index: review.pages.firstIndex(of: page) ?? 0)
            }
            Spacer(minLength: 12)
            Button {
                dismiss()
            } label: {
                Image(systemName: "xmark")
                    .font(.body.weight(.semibold))
                    .foregroundStyle(PulsePalette.text)
                    .frame(width: 44, height: 44)
                    .background(Circle().fill(PulsePalette.ink.opacity(0.1)))
                    .contentShape(Circle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(String(localized: "Fermer", bundle: .module))
            .accessibilityIdentifier(StatsIdentifiers.yearReviewClose)
        }
        .padding(.horizontal, 20)
        .padding(.top, 8)
    }

    @ViewBuilder
    private var bottomBar: some View {
        if let review = model.review {
            ShareCardButton(content: YearReviewShare.content(review.pages.contains(page) ? page : .intro, review: review,
                                                             calendar: model.calendar))
                .labelStyle(.titleAndIcon)
                .buttonStyle(PillButtonStyle(prominent: page == .closing))
                .frame(maxWidth: .infinity)
                .padding(.bottom, 12)
                .padding(.top, 6)
        }
    }
}

/// Le fond des pages : le noir de l'app, et une lumière tramée sur le bord droit qui s'éteint vers le texte, comme sur la carte
/// de partage. `position` (0…1) la fait descendre le long du bord au fil des pages : en haut à droite sur la première, en bas
/// sur la dernière, près du bouton de partage.
struct YearReviewBackground: View, Animatable {
    var position: Double = 0

    nonisolated var animatableData: Double {
        get { position }
        set { position = newValue }
    }

    var body: some View {
        let center = Self.center(position: position)
        ZStack {
            PulsePalette.background
            HalftoneField(spacing: 6, color: PulsePalette.ink.opacity(0.2)) { point in
                0.9 * Halftone.glow(at: point, center: center, spread: 0.32)
            }
        }
        .ignoresSafeArea()
    }

    /// Le centre de la lumière : il descend de (0,92 ; 0,08) à (0,92 ; 0,9) en s'écartant un peu du bord au milieu.
    nonisolated static func center(position: Double) -> CGPoint {
        let share = min(max(position, 0), 1)
        return CGPoint(x: 0.92 + 0.06 * sin(.pi * share), y: 0.08 + 0.82 * share)
    }
}

/// Les points de page : un trait plein pour la page affichée, qui s'étire en glissant d'une page à l'autre, des points pâles
/// pour les autres. Décoratifs : chaque page dit sa position à VoiceOver.
struct YearPageDots: View {
    let count: Int
    let index: Int

    var body: some View {
        HStack(spacing: 7) {
            ForEach(0..<count, id: \.self) { item in
                Capsule()
                    .fill(item == index ? PulsePalette.ink : PulsePalette.ink.opacity(0.28))
                    .frame(width: item == index ? 20 : 6, height: 6)
            }
        }
        .pulseAnimation(.spring(response: 0.4, dampingFraction: 0.75), value: index)
        .accessibilityHidden(true)
    }
}

extension View {
    /// Le bilan de l'année en plein écran sur iPhone ; la feuille du Mac, où les tests tournent, n'a pas de plein écran.
    func yearReviewCover(model: Binding<YearReviewModel?>) -> some View {
        #if os(iOS)
        fullScreenCover(item: model) { YearReviewScreen(model: $0) }
        #else
        sheet(item: model) { YearReviewScreen(model: $0) }
        #endif
    }
}

extension YearReviewModel: Identifiable {}

public extension View {
    /// Ouvre le bilan de l'année tant que `model` n'est pas `nil` (la ligne du Profil).
    func presentsYearReview(_ model: Binding<YearReviewModel?>) -> some View {
        yearReviewCover(model: model)
    }
}
