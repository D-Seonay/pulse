import Foundation
import PulseDomain
import PulseServices
import Testing
@testable import TrainFeature

/// « Organiser en bloc » in the program editor (#247).
@MainActor
struct ProgramEditorBlockTests {
    @Test func aBlockIsSetFromTheMondayOfTheChosenWeekThenRemoved() async throws {
        let fixture = TrainFixture()
        try await fixture.saveProfile()
        let model = ProgramEditorModel(environment: fixture.environment)
        await model.load()
        try await model.adopt("ppl-3")
        let calendar = fixture.environment.calendar
        let now = fixture.environment.now()
        #expect(model.program?.block == nil && model.blockSummary == nil)
        #expect(model.defaultBlockStart == TrainingBlock.nextMonday(after: now, calendar: calendar))
        #expect(model.blockStartChoices.count == 9 && model.blockStartChoices.first == TrainingBlock.monday(of: now, calendar: calendar))

        // A Wednesday chosen: the block starts from the Monday of its week; a duration out of range is brought back to 8 weeks.
        let wednesday = try #require(calendar.date(byAdding: .day, value: 2, to: model.defaultBlockStart))
        try await model.setBlock(weeks: 12, start: wednesday)
        let programID = try #require(model.program?.id)
        let saved = try #require(try await fixture.programs.program(id: programID)?.block)
        #expect(saved.weeks == 8 && saved.start(calendar: calendar) == model.defaultBlockStart)
        #expect(model.blockDetail == "Pas encore commencé")
        #expect(model.blockSummary?.hasPrefix("8 semaines, dès le lundi") == true)

        try await model.removeBlock()
        #expect(model.program?.block == nil)
        #expect(try await fixture.programs.program(id: programID)?.block == nil)
    }

    @Test func thePhasesTextFollowsTheDuration() {
        #expect(ProgramEditorModel.phasesText(weeks: 4).hasPrefix("2 semaines d'accumulation, 1 d'intensification"))
        #expect(ProgramEditorModel.phasesText(weeks: 8).hasPrefix("6 semaines d'accumulation"))
    }

    @Test func providedTemplatesHaveNoBlock() async throws {
        let fixture = TrainFixture()
        try await fixture.saveProfile()
        let model = ProgramEditorModel(environment: fixture.environment)
        for template in model.templates {
            try await model.adopt(template.id)
            #expect(model.program?.block == nil, "\(template.id) is exempt from blocks")
        }
    }
}
