import SwiftUI
import JarvisKit

/// Animated circular core. `activity` (0…1) sets ring speed and must reflect real state;
/// `level` is the live microphone level.
struct JarvisCoreView: View {
    var activity: Double
    var level: Double

    var body: some View {
        TimelineView(.animation) { tl in
            let t = tl.date.timeIntervalSinceReferenceDate
            let speed = 0.15 + activity * 1.6
            GeometryReader { geo in
                let s = min(geo.size.width, geo.size.height)
                ZStack {
                    Circle().fill(RadialGradient(colors: [JTheme.cyan.opacity(0.55 + level * 0.4), JTheme.blue.opacity(0.25), .clear],
                                                 center: .center, startRadius: 2, endRadius: s * (0.32 + level * 0.12)))
                    ring(s * 0.95, width: 1.5, trim: 0.82, angle: t * 20 * speed, opacity: 0.5)
                    ring(s * 0.84, width: 4, trim: 0.35, angle: -t * 45 * speed, opacity: 0.9)
                    ring(s * 0.84, width: 4, trim: 0.18, angle: -t * 45 * speed + 180, opacity: 0.9)
                    ring(s * 0.70, width: 2, trim: 0.66, angle: t * 70 * speed, opacity: 0.7, dash: [4, 6])
                    ring(s * 0.56, width: 6, trim: 0.25, angle: -t * 110 * speed, opacity: 0.85)
                    ring(s * 0.56, width: 6, trim: 0.25, angle: -t * 110 * speed + 180, opacity: 0.85)
                    ring(s * 0.42, width: 1.5, trim: 1, angle: 0, opacity: 0.6)
                    Circle().fill(JTheme.cyan.opacity(0.85)).frame(width: s * (0.16 + level * 0.08)).blur(radius: 6)
                    Circle().fill(Color.white.opacity(0.9)).frame(width: s * 0.07)
                    ForEach(0..<12, id: \.self) { i in
                        Rectangle().fill(JTheme.cyan.opacity(0.6)).frame(width: 2, height: s * 0.04)
                            .offset(y: -s * 0.49).rotationEffect(.degrees(Double(i) * 30 + t * 6 * speed))
                    }
                }
                .frame(width: geo.size.width, height: geo.size.height)
            }
        }
        .accessibilityLabel("J.A.R.V.I.S. core")
    }

    private func ring(_ d: CGFloat, width: CGFloat, trim: CGFloat, angle: Double, opacity: Double, dash: [CGFloat] = []) -> some View {
        Circle().trim(from: 0, to: trim)
            .stroke(JTheme.cyan.opacity(opacity), style: StrokeStyle(lineWidth: width, lineCap: .round, dash: dash))
            .frame(width: d, height: d)
            .rotationEffect(.degrees(angle))
            .shadow(color: JTheme.cyan.opacity(0.6), radius: 4)
    }
}

struct WaveformView: View {
    let levels: [Float]
    var body: some View {
        HStack(alignment: .center, spacing: 2) {
            ForEach(levels.indices, id: \.self) { i in
                Capsule().fill(JTheme.cyan.opacity(0.85))
                    .frame(width: 3, height: max(2, CGFloat(levels[i]) * 34))
            }
        }
        .frame(height: 36)
        .animation(.linear(duration: 0.08), value: levels)
    }
}

struct CoreView: View {
    @EnvironmentObject var app: AppState
    @EnvironmentObject var engine: LLMEngine
    @EnvironmentObject var chat: ChatService
    @EnvironmentObject var voice: VoiceService
    @State private var input = ""
    @FocusState private var focused: Bool

    private var activity: Double {
        if engine.isGenerating { return 1 }
        if voice.isListening || voice.isSpeaking { return 0.6 }
        if case .loading = engine.state { return 0.8 }
        return 0.05
    }

    var body: some View {
        VStack(spacing: 8) {
            header
            ZStack {
                JarvisCoreView(activity: activity, level: Double(voice.levels.suffix(6).reduce(0, +) / 6))
                    .frame(height: focused ? 90 : 170)
                    .animation(.easeInOut, value: focused)
            }
            statusStrip
            if voice.isListening {
                WaveformView(levels: voice.levels)
                Text(voice.transcript.isEmpty ? "Listening…" : voice.transcript).font(.callout).foregroundStyle(JTheme.text).lineLimit(3)
            }
            messagesList
            inputBar
        }
        .padding(.horizontal, 12)
        .padding(.top, 6)
        .onChange(of: voice.isListening) { _, listening in
            if !listening && !voice.transcript.isEmpty {
                let t = voice.transcript
                Task { await send(t) }
            }
        }
    }

    private var header: some View {
        HStack {
            VStack(alignment: .leading, spacing: 1) {
                Text("J.A.R.V.I.S.").font(.system(size: 20, weight: .heavy, design: .monospaced)).foregroundStyle(JTheme.cyan)
                Text("GENESIS v0.1.0 · Owner: \(app.ownerName)").font(.caption2).foregroundStyle(JTheme.dim)
            }
            Spacer()
            Picker("Mode", selection: $app.mode) {
                ForEach(PerformanceMode.allCases) { Text($0.rawValue).tag($0) }
            }
            .pickerStyle(.menu)
            .font(.caption)
        }
    }

    private var statusStrip: some View {
        VStack(spacing: 4) {
            TimelineView(.periodic(from: .now, by: 2)) { _ in
                HStack(spacing: 6) {
                    switch engine.state {
                    case .ready(let n): Badge(text: "MODEL " + n.prefix(22).uppercased(), color: JTheme.good)
                    case .loading(let n): Badge(text: "LOADING " + n.prefix(18).uppercased(), color: JTheme.cyan)
                    case .failed: Badge(text: "MODEL ERROR", color: .red)
                    case .noModel: Badge(text: "NO MODEL", color: .orange)
                    }
                    if engine.isGenerating {
                        Badge(text: String(format: "%.1f TOK/S", engine.liveTokensPerSecond), color: JTheme.cyan)
                    }
                    Spacer()
                    Badge(text: "RAM " + Diagnostics.bytes(Diagnostics.memoryFootprintBytes), color: JTheme.dim)
                    Badge(text: "FREE " + Diagnostics.bytes(Diagnostics.storage.free), color: JTheme.dim)
                }
            }
            if !app.activeDepartments.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack {
                        ForEach(app.activeDepartments, id: \.self) { d in
                            Label(departmentLabel(d), systemImage: "bolt.fill").font(.caption2).foregroundStyle(JTheme.cyan)
                                .padding(5).background(Capsule().fill(JTheme.cyan.opacity(0.12)))
                        }
                        if !engine.activeTask.isEmpty { Text(engine.activeTask).font(.caption2).foregroundStyle(JTheme.dim) }
                    }
                }
            }
        }
    }

    private var messagesList: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 10) {
                    if app.messages.isEmpty {
                        Text("Good day, \(app.ownerName.components(separatedBy: " ").first ?? "sir"). Type a request, hold the mic to speak, or type /help for offline tools.")
                            .font(.callout).foregroundStyle(JTheme.dim).jCard()
                    }
                    ForEach(app.messages) { m in MessageBubble(message: m) }
                    if chat.isBusy && !app.streamingReply.isEmpty {
                        MessageBubble(message: ChatMessage(id: -1, role: "assistant", content: app.streamingReply, created: Date(), meta: "generating…"))
                    }
                    Color.clear.frame(height: 1).id("bottom")
                }
            }
            .scrollDismissesKeyboard(.interactively)
            .onChange(of: app.messages.count) { _, _ in withAnimation { proxy.scrollTo("bottom") } }
            .onChange(of: app.streamingReply) { _, _ in proxy.scrollTo("bottom") }
        }
    }

    private var inputBar: some View {
        HStack(spacing: 8) {
            Button {
                Task {
                    if voice.isListening { voice.stopListening() } else { await voice.startListening() }
                }
            } label: {
                Image(systemName: voice.isListening ? "stop.circle.fill" : "mic.circle.fill").font(.system(size: 30))
                    .foregroundStyle(voice.isListening ? .red : JTheme.cyan)
            }
            TextField("Instruct J.A.R.V.I.S.…", text: $input, axis: .vertical)
                .lineLimit(1...5)
                .focused($focused)
                .padding(10)
                .background(RoundedRectangle(cornerRadius: 12).fill(JTheme.panel))
                .overlay(RoundedRectangle(cornerRadius: 12).stroke(JTheme.cyan.opacity(0.3)))
            if engine.isGenerating {
                Button { engine.cancel() } label: { Image(systemName: "stop.fill").font(.system(size: 22)).foregroundStyle(.red) }
            } else {
                Button {
                    let t = input
                    input = ""
                    Task { await send(t) }
                } label: { Image(systemName: "arrow.up.circle.fill").font(.system(size: 30)) }
                .disabled(input.trimmingCharacters(in: .whitespaces).isEmpty || chat.isBusy)
            }
        }
        .padding(.bottom, 6)
        .alert("Voice", isPresented: Binding(get: { voice.errorMessage != nil }, set: { if !$0 { voice.errorMessage = nil } })) {
            Button("OK", role: .cancel) {}
        } message: { Text(voice.errorMessage ?? "") }
    }

    private func send(_ text: String) async {
        let reply = await chat.send(text, app: app)
        if app.speakResponses && !reply.isEmpty { voice.speak(reply) }
    }
}

struct MessageBubble: View {
    let message: ChatMessage
    @EnvironmentObject var voice: VoiceService
    var isUser: Bool { message.role == "user" }
    var body: some View {
        HStack {
            if isUser { Spacer(minLength: 40) }
            VStack(alignment: .leading, spacing: 4) {
                Text(LocalizedStringKey(message.content)).font(.callout).foregroundStyle(JTheme.text).textSelection(.enabled)
                if !message.meta.isEmpty {
                    Text(message.meta).font(.system(size: 9, design: .monospaced)).foregroundStyle(JTheme.dim)
                }
            }
            .padding(10)
            .background(RoundedRectangle(cornerRadius: 14).fill(isUser ? JTheme.blue.opacity(0.35) : JTheme.panel))
            .overlay(RoundedRectangle(cornerRadius: 14).stroke(JTheme.cyan.opacity(isUser ? 0 : 0.25)))
            .contextMenu {
                Button("Copy") { UIPasteboard.general.string = message.content }
                Button("Speak") { voice.speak(message.content) }
            }
            if !isUser { Spacer(minLength: 20) }
        }
    }
}
