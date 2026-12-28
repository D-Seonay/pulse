import Foundation
import Observation
import PulseDesignSystem
import PulseDomain
import PulseServices

/// The mixed-day screen, from the start screen to the recap. The session state comes from the coordinator, which follows the
/// service; the model keeps what belongs to the screen: the circuit and its loads before the start, the keypad, the current
/// action and the error.
@MainActor
@Observable
public final class MixedModel {
    public enum Phase: Equatable {
        case start(SessionLaunch)
        case running
        case recap(MixedRecapModel)

        public static func == (lhs: Phase, rhs: Phase) -> Bool {
            switch (lhs, rhs) {
            case let (.start(left), .start(right)): left == right
            case (.running, .running): true
            case let (.recap(left), .recap(right)): left === right
            default: false
            }
        }
    }

    /// One round of the start screen's list.
    struct StartRound: Identifiable {
        var round: Int
        var rows: [StartRow]
        var id: Int { round }
    }

    /// One step of the start screen's list: its name and target; `loadText(forStepAt:)` gives a weighted station's cell.
    struct StartRow: Identifiable {
        var position: MixedStepPosition
        var name: String
        var target: String
        var id: String { "\(position.round)-\(position.index)" }
    }

    public private(set) var phase: Phase
    /// The circuit to start, with the loads chosen on the start screen.
    public private(set) var circuit: MixedCircuit
    /// The step (index in `circuit.steps`) whose load the keypad edits; `nil` when the keypad is closed.
    public private(set) var editedStepIndex: Int?
    public internal(set) var isBusy = false
    public private(set) var errorMessage: String?

    /// The keypad's buffer, shown in the edited cell as typed (« 8, »).
    private var loadInput: MixedLoadInput?
    /// Steps whose load was changed by hand: the last loads, read late, do not overwrite them.
    @ObservationIgnored private var editedSteps: Set<Int> = []
    @ObservationIgnored private var hasReadLastLoads = false
    @ObservationIgnored weak var coordinator: MixedCoordinator?
    @ObservationIgnored let environment: MixedEnvironment

    /// The start screen of `launch`, on its day's circuit.
    init(launch: SessionLaunch, circuit: MixedCircuit, coordinator: MixedCoordinator) {
        phase = .start(launch)
        self.circuit = circuit
        self.coordinator = coordinator
        environment = coordinator.environment
    }

    /// A session already going (attached at launch) or already saved: no start screen.
    init(circuit: MixedCircuit, coordinator: MixedCoordinator) {
        phase = .running
        self.circuit = circuit
        self.coordinator = coordinator
        environment = coordinator.environment
    }

    public var recap: MixedRecapModel? {
        if case .recap(let recap) = phase { recap } else { nil }
    }

    func stepName(_ step: MixedStep) -> String {
        environment.stepName(step)
    }

    // MARK: Start

    /// Prefills the weighted stations with the loads of the last session of the day; the template's stay otherwise.
    public func loadStart() async {
        guard case .start(let launch) = phase, !hasReadLastLoads, let dayID = launch.day?.id else { return }
        hasReadLastLoads = true
        let loads = await environment.service.lastLoads(routineDayID: dayID, circuit: circuit)
        for (index, kilograms) in loads.sorted(by: { $0.key < $1.key }) where !editedSteps.contains(index) {
            guard circuit.steps.indices.contains(index), environment.isWeighted(circuit.steps[index]) else { continue }
            circuit = circuit.withLoad(kilograms, forStepAt: index)
        }
    }

    /// The list, round by round.
    var startRounds: [StartRound] {
        let rows = circuit.sequence.map { position in
            StartRow(position: position, name: stepName(position.step), target: Self.target(position.step))
        }
        return Dictionary(grouping: rows, by: \.position.round).sorted { $0.key < $1.key }
            .map { StartRound(round: $0.key, rows: $0.value) }
    }

    /// « 8 km de course »; `nil` without a run step.
    var runDistanceText: String? {
        circuit.runMeters > 0 ? MixedScreenText.runDistance(meters: circuit.runMeters) : nil
    }

    func loadKg(forStepAt index: Int) -> Double? {
        circuit.steps.indices.contains(index) ? circuit.steps[index].loadKg : nil
    }

    /// « 9 kg », « — » on a weighted station without a load yet; `nil` on an unweighted step.
    func loadText(forStepAt index: Int) -> String? {
        guard circuit.steps.indices.contains(index), environment.isWeighted(circuit.steps[index]) else { return nil }
        if index == editedStepIndex, let loadInput {
            return loadInput.text.isEmpty ? "\u{2014}" : "\(loadInput.displayedText) \(loadInput.units.weightSymbol)"
        }
        return circuit.steps[index].loadKg.map { PulseUnits.current.weight($0, maxFractionDigits: 2) } ?? "\u{2014}"
    }

    /// Opens the keypad on the load of a weighted station.
    func editLoad(forStepAt index: Int) {
        guard case .start = phase, circuit.steps.indices.contains(index), environment.isWeighted(circuit.steps[index]) else { return }
        let step = circuit.steps[index]
        editedStepIndex = index
        loadInput = MixedLoadInput(kilograms: step.loadKg, increment: environment.increment(step))
    }

    /// A keypad key: the load changes as it is typed.
    func press(_ key: MixedLoadInput.Key) {
        guard let index = editedStepIndex, var input = loadInput else { return }
        input.apply(key)
        loadInput = input
        editedSteps.insert(index)
        circuit = circuit.withLoad(input.value, forStepAt: index)
    }

    func closeKeypad() {
        editedStepIndex = nil
        loadInput = nil
    }

    /// The keypad's title: « Wall ball · kg ».
    var keypadTitle: String? {
        guard let index = editedStepIndex, circuit.steps.indices.contains(index) else { return nil }
        return "\(stepName(circuit.steps[index])) · \(PulseUnits.current.weightSymbol)"
    }

    /// The keypad's −/+ step: « 1,25 », said « 1,25 kilo ».
    var keypadStep: (text: String, spoken: String) {
        let step = loadInput?.displayedStep ?? 0
        return (PulseFormat.decimal(step, maxFractionDigits: 2), PulseSpoken.displayedWeight(step))
    }

    /// « Démarrer »: the circuit starts with the chosen loads.
    public func start() async {
        guard case .start(let launch) = phase, !isBusy else { return }
        isBusy = true
        defer { isBusy = false }
        closeKeypad()
        do {
            try await environment.service.start(launch, circuit: circuit)
            errorMessage = nil
            if let snapshot = await environment.service.current() { coordinator?.showRunning(snapshot) }
        } catch MixedSessionError.alreadyRunning {
            errorMessage = MixedScreenText.alreadyRunning
        } catch {
            errorMessage = MixedScreenText.startFailed
        }
    }

    /// « Annuler » on the start screen.
    public func cancel() {
        coordinator?.close()
    }

    // MARK: Coordinator transitions

    func showRunning() {
        phase = .running
    }

    func showRecap(_ recap: MixedRecapModel) {
        phase = .recap(recap)
    }

    /// « 1 km », « 1000 m », « 100 rép. »: the target alone, the load having its own cell.
    static func target(_ step: MixedStep) -> String {
        var bare = step
        bare.loadKg = nil
        return MixedText.detail(bare)
    }
}
