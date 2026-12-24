#if DEBUG
import SwiftUI

/// Prepares the tab in memory (program `templateID`, Monday 2 November 2026) then shows the program editor in a stack
/// where tapping a routine opens its editor.
struct ProgramEditorPreviewHost: View {
    var templateID: String? = "ppl-3"
    @State private var train: TrainModel?

    var body: some View {
        NavigationStack {
            if let train {
                ProgramEditorView(model: train.programEditorModel())
                    .navigationDestination(for: TrainDestination.self) { destination in
                        if case .routine(let program, let day) = destination {
                            RoutineEditorView(model: train.routineEditorModel(programID: program, dayID: day))
                        } else if case .run(let program, let day) = destination {
                            RunDayEditorView(model: train.runDayEditorModel(programID: program, dayID: day))
                        }
                    }
            } else {
                ProgressView()
            }
        }
        .task {
            let model = await TrainPreviewSupport.model(now: TrainPreviewSupport.date(day: 2, hour: 9), templateID: templateID)
            await model.refresh()
            train = model
        }
        .preferredColorScheme(.light)
    }
}

/// Shows the editor of the first routine of the in-memory program.
struct RoutineEditorPreviewHost: View {
    var templateID: String? = "ppl-3"
    /// True to show the first exercise expanded, with its settings.
    var expandsFirstExercise = false
    @State private var editor: RoutineEditorModel?

    var body: some View {
        NavigationStack {
            if let editor {
                RoutineEditorView(model: editor)
                    .expandingFirstExercise(expandsFirstExercise)
            } else {
                ProgressView()
            }
        }
        .task {
            let train = await TrainPreviewSupport.model(now: TrainPreviewSupport.date(day: 2, hour: 9), templateID: templateID)
            await train.refresh()
            if let programID = train.program?.id, let dayID = train.routines.first?.day.id {
                editor = train.routineEditorModel(programID: programID, dayID: dayID)
            }
        }
        .preferredColorScheme(.light)
    }
}

/// Shows the editor of the first run of the « Renforcement coureur » program in memory.
struct RunDayEditorPreviewHost: View {
    @State private var editor: RunDayEditorModel?

    var body: some View {
        NavigationStack {
            if let editor {
                RunDayEditorView(model: editor)
            } else {
                ProgressView()
            }
        }
        .task {
            let train = await TrainPreviewSupport.model(now: TrainPreviewSupport.date(day: 2, hour: 9), templateID: "runner-strength")
            await train.refresh()
            if let programID = train.program?.id, let dayID = train.routines.first(where: { $0.day.kind == .run })?.day.id {
                editor = train.runDayEditorModel(programID: programID, dayID: dayID)
            }
        }
        .preferredColorScheme(.light)
    }
}

#Preview("Programme : PPL en 3 jours") {
    ProgramEditorPreviewHost()
}

#Preview("Programme : course et musculation") {
    ProgramEditorPreviewHost(templateID: "runner-strength")
}

#Preview("Programme : aucun") {
    ProgramEditorPreviewHost(templateID: nil)
}

#Preview("Routine : Push") {
    RoutineEditorPreviewHost()
}

#Preview("Routine : Push, exercice déplié, accessibilité XL") {
    RoutineEditorPreviewHost(expandsFirstExercise: true)
        .dynamicTypeSize(.accessibility3)
}

#Preview("Programme : PPL en 3 jours, accessibilité XL") {
    ProgramEditorPreviewHost()
        .dynamicTypeSize(.accessibility3)
}
#endif
