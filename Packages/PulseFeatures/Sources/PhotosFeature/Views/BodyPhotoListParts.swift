import PulseDesignSystem
import PulseDomain
import PulseServices
import SwiftUI

/// A day's title and, on the right, how long ago it was.
struct BodyPhotoDayHeader: View {
    let title: String
    let detail: String

    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            Text(title)
                .font(.headline)
                .foregroundStyle(PulsePalette.text)
                .accessibilityAddTraits(.isHeader)
            Spacer(minLength: 8)
            Text(detail)
                .font(.footnote)
                .foregroundStyle(PulsePalette.text2)
        }
        .accessibilityElement(children: .combine)
    }
}

/// The front, side and back slots of a day, each named underneath. A full slot opens the viewer; an empty one adds a photo of
/// that pose. Slots are portrait (3:4), like the photos, so a full-length shot keeps its head and feet.
struct BodyPhotoSlots: View {
    let model: BodyPhotosModel
    let day: BodyPhotoDay
    let columns: Int
    let onOpen: (BodyPhoto) -> Void
    let onAdd: (BodyPose) -> Void

    var body: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8, alignment: .top), count: columns), spacing: 12) {
            ForEach(BodyPose.allCases, id: \.self) { pose in
                slot(pose)
            }
        }
    }

    @ViewBuilder
    private func slot(_ pose: BodyPose) -> some View {
        if let photo = day.photos[pose] {
            Button { onOpen(photo) } label: {
                named(pose) {
                    PhotoSquare(data: model.thumbnails[photo.id], photoID: photo.id, cache: model.decoded, aspectRatio: 3 / 4)
                }
            }
            .buttonStyle(.plain)
            .accessibilityLabel(model.spokenLabel(of: photo))
            .accessibilityHint(PhotoText.openPhotoHint)
        } else {
            Button { onAdd(pose) } label: {
                named(pose) { emptySlot }
            }
            .buttonStyle(.plain)
            .accessibilityLabel(PhotoText.emptyPoseLabel(pose))
        }
    }

    private func named(_ pose: BodyPose, @ViewBuilder content: () -> some View) -> some View {
        VStack(spacing: 4) {
            content()
            Text(PhotoText.poseName(pose))
                .font(.caption.weight(.semibold))
                .foregroundStyle(PulsePalette.text2)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
        }
        .contentShape(Rectangle())
    }

    /// An empty slot: a dashed frame and a plus.
    private var emptySlot: some View {
        let shape = RoundedRectangle(cornerRadius: PulseMetrics.radiusTiny, style: .continuous)
        return Color.clear
            .aspectRatio(3 / 4, contentMode: .fit)
            .overlay {
                Image(systemName: "plus")
                    .font(.title3.weight(.semibold))
                    .foregroundStyle(PulsePalette.text2)
            }
            .overlay { shape.strokeBorder(PulsePalette.ink.opacity(0.25), style: StrokeStyle(lineWidth: 1, dash: [4, 4])) }
            .contentShape(shape)
    }
}

/// The before / after card at the top of the list: the oldest and newest photo of the first comparable pose side by side, their
/// dates, the gap and the weight change. A tap opens the comparison.
struct BodyPhotoComparePreview: View {
    let model: BodyPhotoCompareModel
    let photos: BodyPhotosModel
    let onOpen: () -> Void

    var body: some View {
        if let before = model.before, let after = model.after {
            Button(action: onOpen) {
                ObsidianCard {
                    VStack(alignment: .leading, spacing: 10) {
                        HStack {
                            Text(PhotoText.previewTitle(model.pose))
                                .pulseEyebrow()
                            Spacer(minLength: 8)
                            Image(systemName: "chevron.right")
                                .font(.footnote.weight(.semibold))
                                .foregroundStyle(PulsePalette.text2)
                        }
                        HStack(alignment: .top, spacing: 8) {
                            side(before, tag: model.beforeTag)
                            side(after, tag: model.afterTag)
                        }
                        if let apart = model.apartText {
                            Text(PhotoText.previewCaption(apart: apart, weight: model.weightText))
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(PulsePalette.text)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                }
            }
            .buttonStyle(PressableButtonStyle())
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(spokenLabel)
            .accessibilityAddTraits(.isButton)
        }
    }

    private func side(_ photo: BodyPhoto, tag: String?) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            BodyPhotoImage(model: photos, photoID: photo.id, contentMode: .fill)
                .frame(maxWidth: .infinity)
                .aspectRatio(3 / 4, contentMode: .fit)
                .clipShape(RoundedRectangle(cornerRadius: PulseMetrics.radiusTiny, style: .continuous))
            if let tag {
                Text(tag)
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(PulsePalette.text)
            }
        }
        .frame(maxWidth: .infinity)
    }

    private var spokenLabel: String {
        [PhotoText.compare, model.sliderSpokenLabel, model.apartText, model.weightSpoken].compactMap(\.self).joined(separator: ", ")
    }
}
