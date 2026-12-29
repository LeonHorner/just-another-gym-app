import Foundation
import Testing

@testable import GymCore

@Suite("Plan cycle")
struct PlanCycleTests {
    private let start = Date(timeIntervalSince1970: 1_800_000_000)
    private let push = TrainingDay(name: "Push")
    private let legs = TrainingDay(name: "Legs")
    private let pull = TrainingDay(name: "Pull")

    private enum Step {
        case train(TrainingDay)
        case skip(TrainingDay)
        case free
    }

    private func date(_ day: Int) -> Date {
        start.addingTimeInterval(Double(day) * 86_400)
    }

    private func makePlan() -> Plan {
        Plan(name: "PPL", versions: [PlanVersion(createdAt: start, days: [push, legs, pull])])
    }

    /// Runs one step per day, beginning the day after the plan was created.
    private func run(_ steps: [Step], plan: Plan? = nil) -> (plan: Plan, sessions: [WorkoutSession])
    {
        var plan = plan ?? makePlan()
        var sessions: [WorkoutSession] = []
        for (index, step) in steps.enumerated() {
            let date = date(index + 1)
            switch step {
            case .train(let day):
                sessions.append(
                    WorkoutSession(
                        planVersionId: plan.versions[0].id,
                        trainingDayId: day.id,
                        startedAt: date
                    )
                )
            case .skip(let day):
                plan.skippedDays.append(SkippedTrainingDay(trainingDayId: day.id, skippedAt: date))
            case .free:
                sessions.append(WorkoutSession(startedAt: date))
            }
        }
        return (plan, sessions)
    }

    private func status(_ steps: Step...) throws -> PlanCycleStatus {
        let (plan, sessions) = run(steps)
        return try #require(PlanCycle.status(of: plan, sessions: sessions))
    }

    // MARK: - Counting

    @Test("A new plan starts in cycle 1 with its first day")
    func newPlan() throws {
        let status = try status()
        #expect(status.number == 1)
        #expect(status.completedCycleCount == 0)
        #expect(status.finishedDayCount == 0)
        #expect(status.totalDayCount == 3)
        #expect(status.nextDay == push)
        #expect(status.undoableSkip == nil)
    }

    @Test("Training advances through the days and ignores free workouts")
    func advancesWithinCycle() throws {
        let status = try status(.train(push), .free)
        #expect(status.nextDay == legs)
        #expect(status.trainedDayIds == [push.id])
        #expect(status.number == 1)
    }

    @Test("Training every day starts the next cycle")
    func completesCycle() throws {
        let status = try status(.train(push), .train(legs), .train(pull), .train(push))
        #expect(status.number == 2)
        #expect(status.trainedDayIds == [push.id])
        #expect(status.nextDay == legs)
    }

    @Test("A day left open by training out of order completes the cycle later")
    func outOfOrder() throws {
        let open = try status(.train(push), .train(pull))
        #expect(open.number == 1)
        #expect(open.nextDay == legs)

        let completed = try status(.train(push), .train(pull), .train(legs))
        #expect(completed.number == 2)
        #expect(completed.nextDay == pull, "continues after the last trained day")
    }

    @Test("Repeating a day does not advance the cycle")
    func repeatedDay() throws {
        let status = try status(.train(push), .train(push))
        #expect(status.number == 1)
        #expect(status.finishedDayCount == 1)
        #expect(status.nextDay == legs)
    }

    // MARK: - Skipping

    @Test("Skipping a day advances to the next one")
    func skipAdvances() throws {
        let status = try status(.train(push), .skip(legs))
        #expect(status.nextDay == pull)
        #expect(status.trainedDayIds == [push.id])
        #expect(status.skippedDayIds == [legs.id])
        #expect(status.undoableSkip?.trainingDayId == legs.id)
    }

    @Test("A cycle of trained and skipped days is complete")
    func skippedDaysCompleteCycle() throws {
        let status = try status(.train(push), .skip(legs), .train(pull))
        #expect(status.number == 2)
        #expect(status.nextDay == push)
        #expect(status.undoableSkip == nil)
    }

    @Test("Undoing a skip restores the state before it, also when it had completed the cycle")
    func undoSkip() throws {
        var (plan, sessions) = run([.train(push), .train(legs), .skip(pull)])
        let skipped = try #require(PlanCycle.status(of: plan, sessions: sessions))
        #expect(skipped.number == 2)
        let skip = try #require(skipped.undoableSkip)

        plan.skippedDays.removeAll { $0.id == skip.id }
        let undone = try #require(PlanCycle.status(of: plan, sessions: sessions))
        #expect(undone.number == 1)
        #expect(undone.nextDay == pull)
    }

    @Test("Training a skipped day after all replaces the skip")
    func trainSkippedDay() throws {
        let status = try status(.skip(push), .train(push))
        #expect(status.trainedDayIds == [push.id])
        #expect(status.skippedDayIds.isEmpty)
        #expect(status.undoableSkip == nil)
        #expect(status.nextDay == legs)
    }

    @Test("Training the day whose skip completed the cycle does not count for the next cycle")
    func trainDayAfterCompletingSkip() throws {
        let status = try status(.train(push), .train(legs), .skip(pull), .train(pull))
        #expect(status.number == 2)
        #expect(status.finishedDayCount == 0)
        #expect(status.nextDay == push)
        #expect(status.undoableSkip == nil)
    }

    @Test("With a single training day, every session after a skip counts")
    func singleDayPlan() throws {
        let plan = Plan(name: "Full body", versions: [PlanVersion(createdAt: start, days: [push])])
        let (updated, sessions) = run([.skip(push), .train(push)], plan: plan)
        #expect(PlanCycle.status(of: updated, sessions: sessions)?.number == 3)
    }

    // MARK: - Day states and restarts

    @Test("Every day has a state in the current cycle")
    func dayStates() throws {
        let status = try status(.train(push), .skip(legs))
        #expect(status.state(ofDay: push.id) == .trained)
        #expect(status.state(ofDay: legs.id) == .skipped)
        #expect(status.state(ofDay: pull.id) == .next)
        #expect(try self.status().state(ofDay: pull.id) == .open)
    }

    @Test("The day of the running workout is running, whatever its state in the cycle")
    func runningDay() throws {
        let status = try status(.train(push), .skip(legs))
        for day in [push, legs, pull] {
            #expect(status.state(ofDay: day.id, runningDayId: day.id) == .running)
        }
        #expect(status.state(ofDay: pull.id, runningDayId: push.id) == .next)
    }

    @Test("Starting an open day needs no notice")
    func startOpenDay() throws {
        let status = try status(.train(push))
        #expect(status.restart(ofDay: legs.id) == nil)
        #expect(status.restart(ofDay: pull.id) == nil)
    }

    @Test("Starting a trained day again does not advance the cycle")
    func restartTrainedDay() throws {
        #expect(try status(.train(push)).restart(ofDay: push.id) == .alreadyTrained)
        #expect(try status(.skip(push), .train(push)).restart(ofDay: push.id) == .alreadyTrained)
    }

    @Test("Starting a skipped day makes it up")
    func startSkippedDay() throws {
        #expect(try status(.train(push), .skip(legs)).restart(ofDay: legs.id) == .makesUpSkip)
    }

    @Test("The day whose skip completed the cycle can be made up until the next workout")
    func startDayOfCompletingSkip() throws {
        let completed = try status(.train(push), .train(legs), .skip(pull))
        #expect(completed.restart(ofDay: pull.id) == .makesUpSkip)
        #expect(completed.state(ofDay: pull.id) == .open)
        #expect(completed.restart(ofDay: push.id) == nil)

        let continued = try status(.train(push), .train(legs), .skip(pull), .train(push))
        #expect(continued.restart(ofDay: pull.id) == nil)
    }

    @Test("A new cycle has no finished days")
    func startDayInNewCycle() throws {
        let status = try status(.train(push), .train(legs), .train(pull))
        #expect(status.restart(ofDay: push.id) == nil)
        #expect(status.restart(ofDay: pull.id) == nil)
    }

    @Test("A single training day is never made up")
    func startSingleDayAfterSkip() throws {
        let plan = Plan(name: "Full body", versions: [PlanVersion(createdAt: start, days: [push])])
        let (updated, sessions) = run([.skip(push)], plan: plan)
        let status = try #require(PlanCycle.status(of: updated, sessions: sessions))
        #expect(status.restart(ofDay: push.id) == nil)
    }

    // MARK: - Duration

    @Test("A plan without a duration never completes")
    func noDuration() throws {
        let status = try status(.train(push), .train(legs), .train(pull))
        #expect(status.durationCycles == nil)
        #expect(!status.isDurationCompleted)
    }

    @Test("The duration completes with the last day of the last planned cycle")
    func durationCompletes() throws {
        var plan = makePlan()
        plan.durationCycles = 1
        let (openPlan, openSessions) = run([.train(push), .train(legs)], plan: plan)
        let open = try #require(PlanCycle.status(of: openPlan, sessions: openSessions))
        #expect(open.durationCycles == 1)
        #expect(!open.isDurationCompleted)

        let (skippedPlan, doneSessions) = run(
            [.train(push), .train(legs), .skip(pull)],
            plan: plan
        )
        let done = try #require(PlanCycle.status(of: skippedPlan, sessions: doneSessions))
        #expect(done.isDurationCompleted)
        #expect(done.nextDay == push)

        var longer = skippedPlan
        longer.durationCycles = 2
        #expect(PlanCycle.status(of: longer, sessions: doneSessions)?.isDurationCompleted == false)
    }

    @Test("A duration below one cycle counts as no duration")
    func invalidDuration() throws {
        var plan = makePlan()
        plan.durationCycles = 0
        let status = try #require(PlanCycle.status(of: plan, sessions: []))
        #expect(status.durationCycles == nil)
    }

    // MARK: - Versions

    @Test("Editing a plan keeps the cycle; removing the last open day completes it")
    func versionChange() throws {
        var (plan, sessions) = run([.train(push), .train(legs)])
        let arms = TrainingDay(name: "Arms")
        plan.versions.append(PlanVersion(createdAt: date(10), days: [push, legs, pull, arms]))
        let extended = try #require(PlanCycle.status(of: plan, sessions: sessions))
        #expect(extended.number == 1)
        #expect(extended.nextDay == pull)
        #expect(extended.finishedDayCount == 2)
        #expect(extended.totalDayCount == 4)

        plan.versions.append(PlanVersion(createdAt: date(11), days: [push, legs]))
        let shortened = try #require(PlanCycle.status(of: plan, sessions: sessions))
        #expect(shortened.number == 2)
        #expect(shortened.nextDay == push)

        sessions.append(
            WorkoutSession(
                planVersionId: plan.versions[2].id,
                trainingDayId: push.id,
                startedAt: date(12)
            )
        )
        #expect(PlanCycle.status(of: plan, sessions: sessions)?.nextDay == legs)
    }

    @Test("A plan without training days has no cycle")
    func emptyPlan() {
        #expect(PlanCycle.status(of: Plan(name: "Empty"), sessions: []) == nil)
        let version = PlanVersion(createdAt: start)
        #expect(PlanCycle.status(of: Plan(name: "Empty", versions: [version]), sessions: []) == nil)
    }

    // MARK: - Backup

    @Test("Skipped days and the duration survive a backup and are optional")
    func backupRoundTrip() throws {
        var (plan, _) = run([.skip(push)])
        plan.durationCycles = 8
        let encoder = JSONEncoder()
        let decoder = JSONDecoder()
        #expect(try decoder.decode(Plan.self, from: encoder.encode(plan)) == plan)

        let legacy = Data(#"{"id":"\#(UUID().uuidString)","name":"Old","versions":[]}"#.utf8)
        #expect(try decoder.decode(Plan.self, from: legacy).skippedDays.isEmpty)
        #expect(try decoder.decode(Plan.self, from: legacy).durationCycles == nil)
    }
}
