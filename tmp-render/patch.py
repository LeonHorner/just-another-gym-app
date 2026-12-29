import re
def sub(p,a,b):
    s=open(p).read(); assert a in s,(p,a); open(p,'w').write(s.replace(a,b,1))
R='App/Sources/AppShell/RootTabView.swift'
sub(R,'''            didRestoreDraft = true
''','''            didRestoreDraft = true
            if let mode = ProcessInfo.processInfo.environment["TMP_SHOT"] {
                tmpShow(mode)
                return
            }
''')
sub(R,'''    private func persistActiveDraft() {
''','''    private func tmpShow(_ mode: String) {
        let version = store.activePlan!.versions.last!
        var day = version.days[1]
        day.name = ProcessInfo.processInfo.environment["TMP_NAME"] ?? "Pull"
        let vm = ActiveWorkoutViewModel.startPlanDay(
            day: day, planVersionId: version.id, gymId: store.snapshot.gyms[0].id, store: store)
        vm.updateSet(exerciseIndex: 0, setIndex: 0, weight: 55, reps: 11, rir: nil, confirmCheckOff: true, store: store)
        let context = RestTimerContext(exerciseName: "Row", setLabel: "1", targetSummary: "")
        if mode == "rest" {
            restTimer.restorePersistedState(.running(context: context, endDate: Date().addingTimeInterval(95), totalSeconds: 95), sessionId: vm.sessionId)
        } else if mode == "finished" {
            restTimer.restorePersistedState(.finished(context: context), sessionId: vm.sessionId)
        }
        activeWorkout = vm
        let minimizes = ProcessInfo.processInfo.environment["TMP_MIN"] == "1"
        showWorkoutCover = mode == "table" || minimizes
        if minimizes && mode != "table" {
            Task { try? await Task.sleep(for: .seconds(2)); showWorkoutCover = false }
        }
    }

    private func persistActiveDraft() {
''')
sub('App/Sources/AppShell/AppLaunch.swift','''        do {
            let container = try ModelC''','''        if ProcessInfo.processInfo.environment["TMP_SHOT"] != nil {
            let store = GymStore.makePreviewStore()
            return .ready(store: store, health: makeHealth(store))
        }
        do {
            let container = try ModelC''')
sub('App/Sources/Training/ActiveWorkoutView.swift','''                                .padding(.vertical, 12)
                            }
                            .tag(index)''','''                                .padding(.vertical, 12)
                            }
                            .defaultScrollAnchor(UnitPoint(x: 0.5, y: Double(ProcessInfo.processInfo.environment["TMP_Y"] ?? "0")!))
                            .tag(index)''')
