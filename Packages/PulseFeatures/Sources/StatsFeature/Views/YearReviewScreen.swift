import PulseDesignSystem
import PulseServices
import SwiftUI

/// « Ton année avec Pulse »: the year review full screen, page by page (swipe horizontally), always dark like the live
/// session and the recap. At the top the page dots and the close button, at the bottom the share of the displayed page. On
/// each page, its pieces enter one after the other and its figures count up, a haptic tick marks the change and the
/// background light slides along the edge.
public struct YearReviewScreen: View {
    private let model: YearReviewModel
    @State private var page: YearReviewPage = .intro
    @Environment(\.dismiss) private var dismiss

    public init(model: YearReviewModel) {
        self.model = model
    }

    /// Opened on a given page (previews, renders).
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

    /// Where the reading is, from 0 (first page) to 1 (last): the background light follows.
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

/// The background of the pages: the app's black, and a halftone light on the right edge that fades toward the text, as on
/// the share card. `position` (0…1) moves it down the edge as the pages go: top right on the first, bottom on the last,
/// near the share button.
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

    /// The center of the light: it goes down from (0.92, 0.08) to (0.92, 0.9), moving slightly away from the edge in the middle.
    nonisolated static func center(position: Double) -> CGPoint {
        let share = min(max(position, 0), 1)
        return CGPoint(x: 0.92 + 0.06 * sin(.pi * share), y: 0.08 + 0.82 * share)
    }
}

/// The page dots: a solid bar for the displayed page, which stretches when sliding from one page to another, pale dots
/// for the others. Decorative: each page tells its position to VoiceOver.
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
    /// The year review full screen on iPhone; the Mac sheet, where the tests run, has no full screen.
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
    /// Opens the year review as long as `model` is not `nil` (the Profile row).
    func presentsYearReview(_ model: Binding<YearReviewModel?>) -> some View {
        yearReviewCover(model: model)
    }
}
