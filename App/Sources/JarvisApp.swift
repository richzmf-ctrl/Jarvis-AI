import SwiftUI

@main
struct JarvisApp: App {
    @StateObject private var app = AppState()
    @StateObject private var security = SecurityService()
    @StateObject private var research = ResearchService()
    @StateObject private var council = CouncilService()
    @StateObject private var chat = ChatService()
    @StateObject private var voice = VoiceService()
    @StateObject private var bench = BenchmarkService()

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(app)
                .environmentObject(app.engine)
                .environmentObject(app.models)
                .environmentObject(app.library)
                .environmentObject(app.evolution)
                .environmentObject(security)
                .environmentObject(research)
                .environmentObject(council)
                .environmentObject(chat)
                .environmentObject(voice)
                .environmentObject(bench)
        }
    }
}
