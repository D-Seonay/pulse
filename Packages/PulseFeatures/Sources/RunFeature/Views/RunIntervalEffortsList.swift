import PulseDesignSystem
import PulseDomain
import SwiftUI

/// The efforts of guided intervals, with the time and pace of each. Each row is read in full: « Effort 3,
/// 400 mètres en 1 minute 32 secondes, allure 3 minutes 50 par kilomètre ».
public struct RunIntervalEffortsList: View {
    private let efforts: [RunIntervalEffort]
    @Environment(\.dynamicTypeSize) private var typeSize

    public init(efforts: [RunIntervalEffort]) {
        self.efforts = efforts
    }

    public var body: some View {
        VStack(spacing: 0) {
            ForEach(Array(efforts.enumerated()), id: \.offset) { index, effort in
                row(effort)
                if index < efforts.count - 1 {
                    Divider().overlay(PulsePalette.line)
                }
            }
        }
    }

    /// Side by side, one under the other at accessibility text sizes.
    private func row(_ effort: RunIntervalEffort) -> some View {
        let line = RunText.effortLine(effort)
        let layout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 2)) : AnyLayout(HStackLayout(spacing: 8))
        return layout {
            Text(line.label)
                .font(.subheadline)
                .foregroundStyle(PulsePalette.text2)
                .frame(maxWidth: .infinity, alignment: .leading)
            Text(line.time)
                .font(PulseFont.value(.body))
                .foregroundStyle(PulsePalette.text2)
            Text(line.pace)
                .font(PulseFont.value(.body))
                .foregroundStyle(PulsePalette.text)
        }
        .padding(.vertical, 10)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(RunText.effortSpoken(effort))
    }
}

#if DEBUG
#Preview("Efforts du fractionné") {
    RunIntervalEffortsList(efforts: RunPreviewSupport.intervalEfforts)
        .padding()
}

#Preview("Efforts, accessibilité 3") {
    RunIntervalEffortsList(efforts: RunPreviewSupport.intervalEfforts)
        .padding()
        .dynamicTypeSize(.accessibility3)
}
#endif
