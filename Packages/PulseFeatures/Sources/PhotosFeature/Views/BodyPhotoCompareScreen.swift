import PulseDesignSystem
import PulseDomain
import SwiftUI

/// La comparaison avant / après, poussée depuis Photos de corps : la pose (seulement celles qui ont deux dates), la scène qui
/// superpose les deux photos avec un trait qu'on fait glisser (ou « Côte à côte »), l'écart, le choix « Glisser | Côte à côte »
/// et la tuile du poids. With more than two dates, each date tag opens the other dates of the pose. Le cache et le verrou sont
/// ceux de la section : l'écran se ferme quand elle se reverrouille.
struct BodyPhotoCompareScreen: View {
    @Bindable var model: BodyPhotoCompareModel
    let photos: BodyPhotosModel
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOverEnabled
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: PulseMetrics.spacing) {
                if model.poses.count > 1 {
                    Picker(PhotoText.pose, selection: $model.pose) {
                        ForEach(model.poses, id: \.self) { Text(PhotoText.poseName($0)).tag($0) }
                    }
                    .pickerStyle(.segmented)
                    .frame(minHeight: 44)
                }
                if let before = model.before, let after = model.after {
                    if model.isSideBySide {
                        sideBySide(before: before, after: after)
                    } else {
                        BodyPhotoCompareStage(model: model, photos: photos, before: before, after: after)
                    }
                    caption
                }
                modePicker
                weightTile
            }
            .padding(PulseMetrics.spacing)
        }
        .pulseScreenBackground(aura: 0.5)
        .navigationTitle(PhotoText.compareTitle)
        .pulseInlineTitle()
        .bodyPhotoPrivacy(photos)
        .onAppear {
            photos.screenAppeared()
            if voiceOverEnabled || typeSize.isAccessibilitySize { model.isSideBySide = true }
        }
        .onDisappear { photos.screenDisappeared() }
        .task(id: [model.before?.id, model.after?.id]) { await model.refreshWeightChange() }
    }

    /// Les deux photos sans superposition : côte à côte, en colonne aux tailles d'accessibilité.
    private func sideBySide(before: BodyPhoto, after: BodyPhoto) -> some View {
        let layout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(spacing: 10))
            : AnyLayout(HStackLayout(alignment: .top, spacing: 10))
        return layout {
            sidePhoto(before, isBefore: true)
            sidePhoto(after, isBefore: false)
        }
    }

    private func sidePhoto(_ photo: BodyPhoto, isBefore: Bool) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            BodyPhotoImage(model: photos, photoID: photo.id, contentMode: .fill)
                .frame(maxWidth: .infinity)
                .aspectRatio(3 / 4, contentMode: .fit)
                .clipShape(RoundedRectangle(cornerRadius: PulseMetrics.radiusTiny, style: .continuous))
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(model.spokenLabel(of: photo))
                .accessibilityAddTraits(.isImage)
            BodyPhotoDateTag(model: model, isBefore: isBefore, onPhoto: false)
        }
    }

    @ViewBuilder
    private var caption: some View {
        if let apart = model.apartText {
            Text(model.isSideBySide ? apart : PhotoText.dragToCompare(apart))
                .font(.footnote)
                .foregroundStyle(PulsePalette.text2)
                .multilineTextAlignment(.center)
                .frame(maxWidth: .infinity)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    /// « Glisser | Côte à côte »: both modes named at once, the current one selected.
    private var modePicker: some View {
        Picker(PhotoText.displayMode, selection: $model.isSideBySide) {
            Text(PhotoText.slide).tag(false)
            Text(PhotoText.sideBySide).tag(true)
        }
        .pickerStyle(.segmented)
        .frame(minHeight: 44)
    }

    @ViewBuilder
    private var weightTile: some View {
        if let text = model.weightText {
            VStack(alignment: .leading, spacing: 10) {
                ObsidianCard {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(PhotoText.weightTrend)
                            .pulseEyebrow()
                        Text(text)
                            .font(PulseFont.value(.title))
                            .foregroundStyle(PulsePalette.text)
                        if let span = model.weightSpanText {
                            Text(span)
                                .font(.subheadline)
                                .foregroundStyle(PulsePalette.text2)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(model.weightSpoken ?? text)
                Text(PhotoText.noJudgement)
                    .font(.footnote)
                    .foregroundStyle(PulsePalette.text2)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}

/// La scène superposée : la photo d'après en fond, celle d'avant découverte jusqu'au trait vertical, qu'on fait glisser (ou qu'on
/// règle par pas de 10 % avec VoiceOver, balayer vers le haut ou le bas). Les étiquettes donnent les deux dates.
private struct BodyPhotoCompareStage: View {
    let model: BodyPhotoCompareModel
    let photos: BodyPhotosModel
    let before: BodyPhoto
    let after: BodyPhoto

    var body: some View {
        GeometryReader { proxy in
            let width = max(proxy.size.width, 1)
            let x = width * model.position
            ZStack(alignment: .leading) {
                BodyPhotoImage(model: photos, photoID: after.id, contentMode: .fill)
                    .frame(width: proxy.size.width, height: proxy.size.height)
                    .clipped()
                BodyPhotoImage(model: photos, photoID: before.id, contentMode: .fill)
                    .frame(width: proxy.size.width, height: proxy.size.height)
                    .clipped()
                    .mask(alignment: .leading) { Rectangle().frame(width: x) }
                Rectangle()
                    .fill(PulsePalette.page)
                    .frame(width: 2)
                    .offset(x: x - 1)
                Circle()
                    .fill(PulsePalette.page)
                    .frame(width: 28, height: 28)
                    .overlay { Image(systemName: "arrow.left.and.right").font(.caption.weight(.bold)) }
                    .foregroundStyle(PulsePalette.ink)
                    .offset(x: x - 14)
            }
            .contentShape(Rectangle())
            // Simultané : un glissé vertical fait défiler l'écran, un glissé horizontal déplace le trait.
            .simultaneousGesture(DragGesture(minimumDistance: 0).onChanged { value in
                guard abs(value.translation.width) >= abs(value.translation.height) else { return }
                model.position = BodyPhotoCompareModel.clamped(value.location.x / width)
            })
        }
        .aspectRatio(3 / 4, contentMode: .fit)
        .clipShape(RoundedRectangle(cornerRadius: PulseMetrics.radius, style: .continuous))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(model.sliderSpokenLabel)
        .accessibilityValue(model.sliderSpokenValue)
        .accessibilityAdjustableAction { direction in
            switch direction {
            case .increment: model.increment()
            case .decrement: model.decrement()
            @unknown default: break
            }
        }
        // After the stage's own accessibility element, so the tags stay reachable on their own.
        .overlay(alignment: .topLeading) { BodyPhotoDateTag(model: model, isBefore: true, onPhoto: true).padding(8) }
        .overlay(alignment: .topTrailing) { BodyPhotoDateTag(model: model, isBefore: false, onPhoto: true).padding(8) }
    }
}

/// The date of the before (or after) photo. With more than two dates it is a menu of the pose's other dates; otherwise plain
/// text. On the stage it sits in a capsule over the photo; side by side, under it.
private struct BodyPhotoDateTag: View {
    let model: BodyPhotoCompareModel
    let isBefore: Bool
    let onPhoto: Bool

    private var current: BodyPhoto? { isBefore ? model.before : model.after }
    private var text: String? { isBefore ? model.beforeTag : model.afterTag }

    var body: some View {
        if let text {
            if model.offersOtherDates {
                Menu {
                    ForEach(model.choices(replacingBefore: isBefore)) { photo in
                        Button {
                            Task { await model.replace(before: isBefore, with: photo) }
                        } label: {
                            if photo.id == current?.id {
                                Label(model.dateText(of: photo), systemImage: "checkmark")
                            } else {
                                Text(model.dateText(of: photo))
                            }
                        }
                    }
                } label: {
                    label(text, opensMenu: true)
                }
                .menuIndicator(.hidden)
                .accessibilityHint(PhotoText.otherDateHint)
            } else {
                label(text, opensMenu: false)
            }
        }
    }

    @ViewBuilder
    private func label(_ text: String, opensMenu: Bool) -> some View {
        let content = HStack(spacing: 4) {
            Text(text)
            if opensMenu {
                Image(systemName: "chevron.down")
                    .font(.caption2.weight(.bold))
                    .accessibilityHidden(true)
            }
        }
        if onPhoto {
            content
                .font(.caption.weight(.semibold))
                .foregroundStyle(PulsePalette.ink)
                .padding(.horizontal, 8)
                .padding(.vertical, 4)
                .frame(minHeight: 28)
                .background(PulsePalette.page.opacity(0.85), in: Capsule())
                // La pastille reste petite sur la photo ; le toucher, lui, couvre 44 pt.
                .frame(minHeight: 44)
                .contentShape(Rectangle())
        } else {
            content
                .font(.footnote.weight(.semibold))
                .foregroundStyle(PulsePalette.text)
                .frame(minHeight: 44, alignment: .leading)
                .contentShape(Rectangle())
        }
    }
}

#if DEBUG
private struct ComparePreview: View {
    @State private var photos: BodyPhotosModel?
    @State private var compare: BodyPhotoCompareModel?

    var body: some View {
        NavigationStack {
            if let photos, let compare {
                BodyPhotoCompareScreen(model: compare, photos: photos)
            } else {
                ProgressView()
            }
        }
        .task {
            let photos = await BodyPhotosPreviewSupport.model()
            await photos.appear()
            compare = photos.makeCompareModel()
            self.photos = photos
        }
    }
}

#Preview("Comparer") {
    ComparePreview()
}

#Preview("Comparer, accessibilité 3") {
    ComparePreview()
        .dynamicTypeSize(.accessibility3)
}
#endif
