import shutil
def sub(p,a,b):
    s=open(p).read(); assert a in s,(p,a); open(p,'w').write(s.replace(a,b,1))
shutil.copy('tmp-render/Seed.swift','App/Sources/AppShell/TmpSeed.swift')
sub('App/Sources/AppShell/RootTabView.swift','selectedTab: AppTab = .training','selectedTab: AppTab = TmpSeed.mode == nil ? .training : .statistics')
sub('App/Sources/AppShell/AppLaunch.swift','''        do {
            let container = try ModelC''','''        if TmpSeed.mode != nil, let store = try? TmpSeed.makeStore() {
            return .ready(store: store, health: makeHealth(store))
        }
        do {
            let container = try ModelC''')
S='App/Sources/Statistics/StatisticsView.swift'
sub(S,'''            .background(Color(.systemGroupedBackground))
            .navigationTitle(String(appLocalized: "Statistics"))''','''            .defaultScrollAnchor(UnitPoint(x: 0.5, y: TmpSeed.scrollY))
            .onAppear { if path.isEmpty { path = TmpSeed.path(store) } }
            .background(Color(.systemGroupedBackground))
            .navigationTitle(String(appLocalized: "Statistics"))''')
V='App/Sources/Statistics/VariantStatisticsView.swift'
sub(V,'.navigationSubtitle(variant.map(AppFormatting.variantName) ?? "")','.navigationSubtitle(ProcessInfo.processInfo.environment["TMP_OFF"] == "sub" ? "" : variant.map(AppFormatting.variantName) ?? "")')
sub(V,'            } else if !points.isEmpty {','            } else if !points.isEmpty, ProcessInfo.processInfo.environment["TMP_OFF"] != "chart" {')
