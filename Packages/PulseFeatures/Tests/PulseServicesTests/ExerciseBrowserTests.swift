import Foundation
import PulseContent
import PulseDomain
@testable import PulseServices
import Testing

struct ExerciseBrowserTests {
    private let all = ExerciseDirectory(library: .bundled, userExercises: []).active

    @Test func searchIgnoresAccentsAndPutsRecentsFirst() {
        let found = ExerciseBrowser.results(all, query: "developpe couche",
                                            recent: [.content(id: "bench-press-dumbbell")])
        #expect(found.first?.reference == .content(id: "bench-press-dumbbell"))
        #expect(found.contains { $0.reference == .content(id: "bench-press-barbell") })
        let filtered = ExerciseBrowser.results(all, query: "", filter: ExerciseFilter(group: .arms, equipment: [.cable]))
        #expect(!filtered.isEmpty)
        #expect(filtered.allSatisfy { $0.primaryMuscles.contains { MuscleGroup($0) == .arms } && $0.equipment == .cable })
    }

    @Test func everyQueryWordMustAppear() {
        let found = ExerciseBrowser.results(all, query: "COUCHÉ haltères")
        #expect(!found.isEmpty)
        #expect(found.allSatisfy { SearchText.fold($0.name).contains("couche") })
        #expect(ExerciseBrowser.results(all, query: "couche zzzz").isEmpty)
    }

    @Test func searchAlsoMatchesTheEnglishName() throws {
        let english = try #require(all.compactMap(\.englishName).first)
        let found = ExerciseBrowser.results(all, query: english)
        #expect(found.contains { $0.englishName == english })
    }

    @Test func nonRecentsAreSortedAlphabeticallyInFrench() {
        let found = ExerciseBrowser.results(all, query: "")
        let names = found.map(\.name)
        #expect(names == names.sorted { $0.localizedStandardCompare($1) == .orderedAscending })
        #expect(found.count == all.count)
    }

    @Test func favoritesComeBeforeRecentsThenAlphabetical() {
        let recent: [ExerciseReference] = [.content(id: "plank"), .content(id: "pec-deck-machine")]
        let favorites: Set<ExerciseReference> = [.content(id: "pec-deck-machine"), .content(id: "barbell-curl")]
        let found = ExerciseBrowser.results(all, query: "", recent: recent, favorites: favorites)
        // The recent favorite first, then the other favorite, then the recent one that is not a favorite.
        #expect(found.prefix(3).map(\.reference)
            == [.content(id: "pec-deck-machine"), .content(id: "barbell-curl"), .content(id: "plank")])
        #expect(found.count == all.count)
        let filtered = ExerciseBrowser.results(all, query: "", filter: ExerciseFilter(group: .chest), favorites: favorites)
        #expect(filtered.first?.reference == .content(id: "pec-deck-machine"))
        #expect(!filtered.contains { $0.reference == .content(id: "barbell-curl") })
    }

    @Test func recentsFollowTheirOwnOrderAndIgnoreUnmatchedOnes() {
        let recent: [ExerciseReference] = [.content(id: "triceps-pushdown-cable"), .content(id: "pec-deck-machine"), .user(id: UUID())]
        let found = ExerciseBrowser.results(all, query: "", recent: recent)
        #expect(found.prefix(2).map(\.reference) == Array(recent.prefix(2)))
        #expect(found.count == all.count)
        let narrowed = ExerciseBrowser.results(all, query: "", filter: ExerciseFilter(group: .chest), recent: recent)
        #expect(narrowed.first?.reference == .content(id: "pec-deck-machine"))
        #expect(!narrowed.contains { $0.reference == .content(id: "triceps-pushdown-cable") })
    }

    // MARK: - Broader search

    private func ids(_ query: String, filter: ExerciseFilter = ExerciseFilter()) -> [String] {
        ExerciseBrowser.results(all, query: query, filter: filter).compactMap {
            if case .content(let id) = $0.reference { id } else { nil }
        }
    }

    @Test func nameMatchesComeBeforeMuscleMatches() throws {
        let found = ids("triceps")
        // The close-grip bench has the triceps as a primary muscle without naming it: it comes up, but after the exercises that name it.
        let closeGrip = try #require(found.firstIndex(of: "close-grip-bench-press"))
        let pushdown = try #require(found.firstIndex(of: "triceps-pushdown-cable"))
        #expect(pushdown < closeGrip)
        let names = ExerciseBrowser.results(all, query: "triceps").prefix(4).map { SearchText.fold($0.name) }
        #expect(names.allSatisfy { $0.contains("triceps") })
    }

    @Test func musclesAndNicknamesFindExercises() {
        #expect(ids("pecs").contains("pec-deck-machine"))
        #expect(ids("pecs").contains("bench-press-barbell"))
        #expect(ids("ischios").contains("lying-leg-curl-machine"))
        #expect(ids("fessier").contains("hip-thrust-barbell"))
        #expect(ids("glutes").contains("hip-thrust-barbell"))
        #expect(ids("dos").contains("pull-up"))
        #expect(ids("mollet").contains("seated-calf-raise-machine"))
    }

    @Test func equipmentWordsCombineWithNames() {
        let found = ids("curl poulie")
        #expect(found.contains("cable-curl"))
        #expect(!found.contains("barbell-curl"))
        #expect(ids("poids du corps").contains("push-up"))
    }

    @Test func gymAbbreviationsExpand() {
        #expect(ids("dc").prefix(3).contains("bench-press-barbell"))
        #expect(ids("sdt").contains("deadlift-barbell"))
        #expect(ids("rdl").contains("romanian-deadlift-barbell"))
        #expect(ids("dc halteres").first == "bench-press-dumbbell")
    }

    @Test func pluralAndSingularAreTheSame() {
        #expect(Set(ids("traction")) == Set(ids("tractions")))
        #expect(ids("haltere").contains("bench-press-dumbbell"))
    }

    @Test func aTypoIsForgivenOnlyWhenNothingMatchesExactly() {
        let outcome = ExerciseBrowser.search(all, query: "devlopé couché")
        #expect(outcome.isApproximate)
        #expect(outcome.exercises.contains { $0.reference == .content(id: "bench-press-barbell") })
        #expect(ExerciseBrowser.search(all, query: "sqaut").exercises.contains { $0.reference == .content(id: "back-squat-barbell") })
        #expect(ExerciseBrowser.search(all, query: "tracton").exercises.contains { $0.reference == .content(id: "pull-up") })
        let exact = ExerciseBrowser.search(all, query: "développé couché")
        #expect(!exact.isApproximate)
        #expect(ExerciseBrowser.search(all, query: "zzzzzz").exercises.isEmpty)
    }

    @Test func groupFilterUsesEveryPrimaryMuscle() {
        // Assisted dips: triceps then chest as primary muscles.
        #expect(ids("", filter: ExerciseFilter(group: .chest)).contains("assisted-dips-machine"))
        #expect(ids("", filter: ExerciseFilter(group: .arms)).contains("assisted-dips-machine"))
    }

    @Test func refinedFiltersCombine() {
        let homeGym = ExerciseFilter(equipment: [.dumbbell, .bodyweight])
        #expect(ExerciseBrowser.results(all, query: "", filter: homeGym).allSatisfy { [.dumbbell, .bodyweight].contains($0.equipment) })
        let glutes = ExerciseFilter(group: .legs, muscle: .glutes, kind: .isolation)
        let found = ExerciseBrowser.results(all, query: "", filter: glutes)
        #expect(!found.isEmpty)
        #expect(found.allSatisfy { $0.primaryMuscles.contains(.glutes) && !$0.isCompound })
        let oneSide = ExerciseBrowser.results(all, query: "", filter: ExerciseFilter(unilateralOnly: true))
        #expect(!oneSide.isEmpty && oneSide.allSatisfy(\.isUnilateral))
        let favorites: Set<ExerciseReference> = [.content(id: "plank")]
        #expect(ExerciseBrowser.results(all, query: "", filter: ExerciseFilter(favoritesOnly: true), favorites: favorites)
            .map(\.reference) == [.content(id: "plank")])
    }

    @Test func changingGroupDropsAMuscleOutsideIt() {
        var filter = ExerciseFilter(group: .legs, muscle: .glutes)
        filter.select(group: .chest)
        #expect(filter.muscle == nil && filter.group == .chest)
        filter = ExerciseFilter(muscle: .chest)
        filter.select(group: .chest)
        #expect(filter.muscle == .chest)
        #expect(ExerciseFilter(equipment: [.cable, .band], favoritesOnly: true).refinementCount == 3)
        #expect(ExerciseFilter().isEmpty && !ExerciseFilter(group: .core).isEmpty)
    }

    /// « Tous » (or the chosen group tapped a second time) also clears the muscle: otherwise « Tous » looks selected while the
    /// list stays filtered on that muscle.
    @Test func allGroupsAlsoDropsTheMuscle() {
        var filter = ExerciseFilter(group: .legs, muscle: .glutes, equipment: [.cable], favoritesOnly: true)
        filter.select(group: nil)
        #expect(filter.group == nil && filter.muscle == nil)
        #expect(filter.equipment == [.cable] && filter.favoritesOnly)
        filter = ExerciseFilter(muscle: .chest)
        filter.select(group: nil)
        #expect(filter.muscle == nil && filter.isEmpty)
    }

    /// « Tous » is lit only with no group and no muscle: a muscle chosen in the sheet, with no group, already filters the list.
    @Test func allMusclesChipNeedsNeitherGroupNorMuscle() {
        #expect(ExerciseFilter().coversAllMuscles)
        #expect(ExerciseFilter(equipment: [.cable], favoritesOnly: true).coversAllMuscles)
        #expect(!ExerciseFilter(muscle: .glutes).coversAllMuscles)
        #expect(!ExerciseFilter(group: .legs).coversAllMuscles)
    }

    @Test func distanceAllowsOneSwapOrEdit() {
        #expect(ExerciseSearch.distance("squat", "sqaut", limit: 2) == 1)
        #expect(ExerciseSearch.distance("curl", "crul", limit: 2) == 1)
        #expect(ExerciseSearch.distance("press", "pres", limit: 2) == 1)
        #expect(ExerciseSearch.distance("rowing", "tirage", limit: 2) > 1)
    }
}
