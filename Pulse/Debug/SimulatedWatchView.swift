#if DEBUG
import PulseWatchLink
import SwiftUI

/// L'écran de la montre simulée (spec V2c §8 point 5), ouvert depuis l'écran de debug « Données ». Debug seulement.
struct SimulatedWatchView: View {
    @State private var watch: SimulatedWatch

    init(watch: SimulatedWatch) {
        _watch = State(initialValue: watch)
    }

    var body: some View {
        List {
            stateSection
            if let set = watch.state?.current, watch.state?.ending == nil { setSection(set) }
            if let rest = watch.state?.rest, watch.state?.ending == nil { restSection(rest) }
            workoutSection
            linkSection
        }
        .navigationTitle(String(localized: "Montre simulée"))
        .task { await watch.attach() }
        .onDisappear { watch.detach() }
    }

    // MARK: État

    private var stateSection: some View {
        Section(String(localized: "Dernier état publié")) {
            if let state = watch.state {
                LabeledContent(String(localized: "Séance"), value: state.title)
                LabeledContent(String(localized: "Séries faites"), value: "\(state.doneSets) / \(state.plannedSets)")
                if let ending = state.ending {
                    Text(ending == .abandoned ? String(localized: "Séance abandonnée") : String(localized: "Séance terminée"))
                } else if state.current == nil {
                    Text(WatchSessionText.allSetsDone)
                }
            } else {
                Text(WatchSessionText.noSession)
            }
            Button(String(localized: "Demander l'état")) { Task { await watch.requestState() } }
                .disabled(watch.isUnreachable)
            if let message = watch.message {
                Text(message)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        }
    }

    // MARK: Série

    private func setSection(_ set: WatchSet) -> some View {
        let unit = watch.state?.weightUnit ?? .kg
        return Section(WatchSessionText.setTitle(set)) {
            Text(set.exerciseName)
            Text(WatchSessionText.values(set, weightKg: watch.weightKg, reps: watch.reps,
                                         durationSeconds: watch.durationSeconds, unit: unit))
                .font(.title3.monospacedDigit())
            if set.load != .bodyweight || set.load == .external {
                crownRow(String(localized: "Charge"), field: .weight)
            }
            if set.tracksDuration {
                crownRow(String(localized: "Durée"), field: .duration)
            } else {
                crownRow(String(localized: "Répétitions"), field: .reps)
            }
            Button(String(localized: "Valider")) { Task { await watch.validate() } }
                .disabled(!watch.canValidate || watch.isUnreachable)
        }
    }

    /// La couronne simulée : − et + font un cran, dans l'unité affichée (`WatchCrownStepper`).
    private func crownRow(_ name: String, field: WatchValueField) -> some View {
        HStack {
            Text(name)
            Spacer()
            Button { watch.stepCrown(field, steps: -1) } label: { Image(systemName: "minus.circle") }
                .accessibilityLabel(String(localized: "Diminuer : \(name)"))
            Button { watch.stepCrown(field, steps: 1) } label: { Image(systemName: "plus.circle") }
                .accessibilityLabel(String(localized: "Augmenter : \(name)"))
        }
        .buttonStyle(.borderless)
        .disabled(watch.isUnreachable)
    }

    // MARK: Repos

    private func restSection(_ rest: WatchRest) -> some View {
        Section(String(localized: "Repos")) {
            LabeledContent(String(localized: "Fin du repos")) { Text(rest.endsAt, style: .timer) }
            if let next = rest.nextSet { LabeledContent(String(localized: "Ensuite"), value: next) }
            HStack {
                Button(String(localized: "−30 s")) { Task { await watch.adjustRest(by: -30) } }
                Spacer()
                Button(String(localized: "+30 s")) { Task { await watch.adjustRest(by: 30) } }
                Spacer()
                Button(String(localized: "Passer")) { Task { await watch.skipRest() } }
            }
            .buttonStyle(.borderless)
            .disabled(watch.isUnreachable)
        }
    }

    // MARK: Santé

    private var workoutSection: some View {
        Section {
            Toggle(String(localized: "Séance HealthKit en cours"),
                   isOn: Binding(get: { watch.workoutRunning }, set: { watch.setWorkoutRunning($0) }))
            Button(String(localized: "Rapport : écrit")) { Task { await watch.sendReport(saved: true) } }
            Button(String(localized: "Rapport : jeté")) { Task { await watch.sendReport(saved: false) } }
        } header: {
            Text(String(localized: "Séance HealthKit"))
        } footer: {
            Text(String(localized: """
                Le statut part avec chaque commande : en cours, la montre dit avoir mesuré la séance depuis le moment où tu \
                l'allumes. « Écrit » envoie un identifiant d'entraînement neuf, que Santé ne connaît pas : le rattrapage de la \
                passation écrira donc plus tard. « Jeté » laisse l'iPhone écrire le sien.
                """))
        }
    }

    // MARK: Liaison

    private var linkSection: some View {
        Section {
            Toggle(String(localized: "Montre injoignable"),
                   isOn: Binding(get: { watch.isUnreachable }, set: { unreachable in
                       Task { await watch.setUnreachable(unreachable) }
                   }))
            if watch.pendingReports > 0 {
                Text(String(localized: "\(watch.pendingReports) compte(s) rendu(s) en attente"))
                    .font(.footnote)
            }
        } header: {
            Text(String(localized: "Liaison"))
        } footer: {
            Text(String(localized: """
                Injoignable : les commandes et les demandes sont refusées, comme sur la montre ; les comptes rendus attendent \
                la liaison, comme un transfert en file.
                """))
        }
    }
}
#endif
