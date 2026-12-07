import SwiftUI
import JarvisKit

enum JTab: Int, CaseIterable, Identifiable {
    case core, council, lab, library, evolution, projects, studio, settings
    var id: Int { rawValue }
    var title: String {
        switch self {
        case .core: return "Core"
        case .council: return "Council"
        case .lab: return "Lab"
        case .library: return "Library"
        case .evolution: return "Evolve"
        case .projects: return "Projects"
        case .studio: return "Studio"
        case .settings: return "System"
        }
    }
    var icon: String {
        switch self {
        case .core: return "circle.hexagongrid.circle"
        case .council: return "person.3.sequence"
        case .lab: return "flask"
        case .library: return "books.vertical"
        case .evolution: return "arrow.triangle.branch"
        case .projects: return "folder"
        case .studio: return "pencil.and.ruler"
        case .settings: return "gearshape"
        }
    }
}

struct RootView: View {
    @EnvironmentObject var app: AppState
    @EnvironmentObject var security: SecurityService
    @EnvironmentObject var research: ResearchService
    @Environment(\.scenePhase) private var scenePhase
    @State private var tab: JTab = .core

    var body: some View {
        ZStack {
            JTheme.background
            VStack(spacing: 0) {
                Group {
                    switch tab {
                    case .core: CoreView()
                    case .council: CouncilView()
                    case .lab: InventionLabView()
                    case .library: LibraryView()
                    case .evolution: EvolutionView()
                    case .projects: ProjectsView()
                    case .studio: StudioView()
                    case .settings: SettingsView()
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                tabBar
            }
            if app.faceIDEnabled && !security.isUnlocked {
                LockView()
            }
        }
        .preferredColorScheme(.dark)
        .tint(JTheme.cyan)
        .onChange(of: scenePhase) { _, phase in
            switch phase {
            case .background:
                research.handleBackground(app: app)
                if app.faceIDEnabled { security.isUnlocked = false }
            case .active:
                app.models.refresh()
            default: break
            }
        }
        .task {
            if app.faceIDEnabled && !security.isUnlocked { await security.authenticate() }
            await autoLoadModel()
        }
    }

    private var tabBar: some View {
        HStack(spacing: 0) {
            ForEach(JTab.allCases) { t in
                Button {
                    tab = t
                } label: {
                    VStack(spacing: 3) {
                        Image(systemName: t.icon).font(.system(size: 17, weight: tab == t ? .bold : .regular))
                        Text(t.title).font(.system(size: 9, weight: .semibold))
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 7)
                    .foregroundStyle(tab == t ? JTheme.cyan : JTheme.dim)
                    .background(tab == t ? JTheme.cyan.opacity(0.1) : .clear, in: RoundedRectangle(cornerRadius: 10))
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 4)
        .padding(.top, 4)
        .background(JTheme.deep.opacity(0.96).overlay(Rectangle().frame(height: 0.5).foregroundStyle(JTheme.cyan.opacity(0.3)), alignment: .top))
    }

    private func autoLoadModel() async {
        guard app.autoLoadModel, !app.engine.isReady,
              let file = UserDefaults.standard.string(forKey: "activeModelFile"),
              let model = app.models.models.first(where: { $0.url.lastPathComponent == file }) else { return }
        await app.engine.load(url: model.url, contextTokens: app.mode.contextTokens)
    }
}

struct LockView: View {
    @EnvironmentObject var security: SecurityService
    var body: some View {
        ZStack {
            JTheme.deep.ignoresSafeArea()
            VStack(spacing: 24) {
                JarvisCoreView(activity: 0.2, level: 0).frame(width: 180, height: 180)
                Text("J.A.R.V.I.S. LOCKED").font(.system(.headline, design: .monospaced)).foregroundStyle(JTheme.cyan)
                Button { Task { await security.authenticate() } } label: {
                    Label("Unlock with \(security.biometryName)", systemImage: "faceid").padding(.horizontal)
                }
                .buttonStyle(.borderedProminent)
                if let e = security.lastError { Text(e).font(.caption).foregroundStyle(.secondary) }
            }
        }
    }
}
