import shutil
def sub(p,a,b):
    s=open(p).read(); assert a in s,(p,a); open(p,'w').write(s.replace(a,b,1))
shutil.copy('tmp-render/Seed.swift','App/Sources/AppShell/TmpSeed.swift')
R='App/Sources/AppShell/RootTabView.swift'
sub(R,'selectedTab: AppTab = .training','selectedTab: AppTab = ["plans","plantab","emptyplans"].contains(TmpSeed.mode ?? "") ? .plans : .training')
sub(R,'plansSection: PlansSection = .trainingPlan','plansSection: PlansSection = ["plans","emptyplans"].contains(TmpSeed.mode ?? "") ? .singleWorkouts : .trainingPlan')
sub('App/Sources/AppShell/AppLaunch.swift','''        do {
            let container = try ModelC''','''        if TmpSeed.mode != nil, let store = try? TmpSeed.makeStore() {
            return .ready(store: store, health: makeHealth(store))
        }
        do {
            let container = try ModelC''')
H='App/Sources/Training/HomeView.swift'
sub(H,'''            .navigationDestination(item: $openedPlannedWorkoutId)''','''            .defaultScrollAnchor(UnitPoint(x: 0.5, y: TmpSeed.scrollY))
            .task {
                guard !tmpDone, let first = store.snapshot.plannedWorkouts.first(where: { $0.note != nil }) else { return }
                tmpDone = true
                switch TmpSeed.mode {
                case "detail": openedPlannedWorkoutId = first.id
                case "editor", "editoropen": editedPlannedWorkout = first
                case "calendar": showCalendarSheet = true
                default: break
                }
            }
            .navigationDestination(item: $openedPlannedWorkoutId)''')
sub(H,'    @State private var openedPlannedWorkoutId: UUID?\n','    @State private var openedPlannedWorkoutId: UUID?\n    @State private var tmpDone = false\n')
E='App/Sources/PlannedWorkouts/PlannedWorkoutEditorView.swift'
sub(E,'            .dismissibleKeyboard()','''            .defaultScrollAnchor(UnitPoint(x: 0.5, y: TmpSeed.scrollY))
            .onAppear { if TmpSeed.mode == "editoropen" { openExercises = [PlanEditorExerciseKey(day: draft.plan.days[0], index: 2)] } }
            .dismissibleKeyboard()''')
