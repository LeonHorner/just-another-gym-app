import shutil
def sub(p, a, b):
    s = open(p).read(); assert a in s, (p, a); open(p, "w").write(s.replace(a, b, 1))
shutil.copy("shots/DemoSeed.swift", "App/Sources/AppShell/DemoSeed.swift")
sub("App/Sources/JustAnotherGymApp.swift", "GymStore(modelContainer: container)", "DemoSeed.makeStore()")
r = "App/Sources/AppShell/RootTabView.swift"
sub(r, "selectedTab: AppTab = .training", "selectedTab: AppTab = DemoSeed.tab")
sub(r, "            restoreActiveWorkoutIfNeeded()\n", """            if DemoSeed.screen == "workout", let version = store.activePlan?.latestVersion, case let day = version.days[1] {
                launchWorkout(.planDay(version, day, store.lastSelectedGymId))
                activeWorkout?.toggleCheckOff(exerciseIndex: 0, setIndex: 0, store: store)
            }
""")
sub("App/Sources/Training/HomeView.swift", "showCalendarSheet = false", "showCalendarSheet = DemoSeed.screen == \"calendar\"")
