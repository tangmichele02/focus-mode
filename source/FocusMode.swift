import SwiftUI
import AppKit
import UniformTypeIdentifiers

// MARK: - The apps we block

struct BlockedApp: Codable, Identifiable, Hashable {
    var id: String { bundleID }
    let name: String
    let bundleID: String
    let path: String
}

// MARK: - The brain of the app

final class FocusModel: ObservableObject {
    static let shared = FocusModel()

    @Published var apps: [BlockedApp] = [] { didSet { save() } }
    @Published var minutes: Int = UserDefaults.standard.object(forKey: "minutes") as? Int ?? 25 {
        didSet { UserDefaults.standard.set(minutes, forKey: "minutes") }
    }
    @Published var isFocusing = false
    @Published var secondsLeft = 0
    @Published var totalSeconds = 1
    @Published var lastBlocked: String?
    @Published var blockedCount = 0
    @Published var showDone = false

    private var endDate = Date()
    private var timer: Timer?
    private var launchWatcher: NSObjectProtocol?

    init() {
        load()
        if apps.isEmpty {
            for path in ["/Applications/Firefox.app", "/Applications/Discord.app"] {
                addApp(url: URL(fileURLWithPath: path))
            }
        }
    }

    // Adding & removing apps
    func addApp(url: URL) {
        guard let bundle = Bundle(url: url), let id = bundle.bundleIdentifier else { return }
        guard id != Bundle.main.bundleIdentifier else { return }           // don't block ourselves!
        guard !apps.contains(where: { $0.bundleID == id }) else { return }
        let name = (bundle.object(forInfoDictionaryKey: "CFBundleDisplayName") as? String)
            ?? (bundle.object(forInfoDictionaryKey: "CFBundleName") as? String)
            ?? url.deletingPathExtension().lastPathComponent
        apps.append(BlockedApp(name: name, bundleID: id, path: url.path))
    }

    func remove(_ app: BlockedApp) { apps.removeAll { $0.id == app.id } }

    func icon(for app: BlockedApp) -> NSImage { NSWorkspace.shared.icon(forFile: app.path) }

    // Starting & stopping
    func start() {
        totalSeconds = minutes * 60
        secondsLeft = totalSeconds
        endDate = Date().addingTimeInterval(TimeInterval(totalSeconds))
        lastBlocked = nil
        blockedCount = 0
        isFocusing = true

        closeBlockedApps()
        timer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in self?.tick() }
        launchWatcher = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didLaunchApplicationNotification, object: nil, queue: .main
        ) { [weak self] note in
            if let running = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication {
                self?.block(running)
            }
        }
    }

    func stop(finished: Bool) {
        timer?.invalidate(); timer = nil
        if let w = launchWatcher { NSWorkspace.shared.notificationCenter.removeObserver(w) }
        launchWatcher = nil
        isFocusing = false
        if finished {
            showDone = true
            NSApp.activate(ignoringOtherApps: true)
        }
    }

    private func tick() {
        secondsLeft = max(0, Int(endDate.timeIntervalSinceNow.rounded()))
        closeBlockedApps()
        if secondsLeft == 0 { stop(finished: true) }
    }

    private func closeBlockedApps() {
        for running in NSWorkspace.shared.runningApplications { block(running) }
    }

    private func block(_ running: NSRunningApplication) {
        guard isFocusing, !running.isTerminated,
              let id = running.bundleIdentifier,
              let match = apps.first(where: { $0.bundleID == id }) else { return }
        running.forceTerminate()
        lastBlocked = match.name
        blockedCount += 1
        NSApp.activate(ignoringOtherApps: true)
        NSApp.windows.first?.makeKeyAndOrderFront(nil)
    }

    // Remembering your list
    private func save() {
        if let data = try? JSONEncoder().encode(apps) { UserDefaults.standard.set(data, forKey: "apps") }
    }
    private func load() {
        if let data = UserDefaults.standard.data(forKey: "apps"),
           let saved = try? JSONDecoder().decode([BlockedApp].self, from: data) { apps = saved }
    }
}

// MARK: - Colors

extension Color {
    static let focusPurple = Color(red: 0.42, green: 0.33, blue: 0.95)
    static let focusPink   = Color(red: 0.93, green: 0.35, blue: 0.62)
}
let focusGradient = LinearGradient(colors: [.focusPurple, .focusPink], startPoint: .topLeading, endPoint: .bottomTrailing)

// MARK: - Main screen

struct ContentView: View {
    @ObservedObject var model = FocusModel.shared

    var body: some View {
        ZStack {
            if model.isFocusing { FocusingView(model: model).transition(.opacity) }
            else { SetupView(model: model).transition(.opacity) }
        }
        .animation(.easeInOut(duration: 0.3), value: model.isFocusing)
        .frame(width: 420, height: 600)
        .alert("🎉 Great job!", isPresented: $model.showDone) {
            Button("Yay!") {}
        } message: {
            Text("You focused for \(model.totalSeconds / 60) minutes. Your apps are unblocked now.")
        }
    }
}

// MARK: - Before you start

struct SetupView: View {
    @ObservedObject var model: FocusModel
    let presets = [15, 25, 45, 60]

    var body: some View {
        VStack(spacing: 20) {
            // Header
            VStack(spacing: 6) {
                ZStack {
                    Circle().fill(focusGradient).frame(width: 64, height: 64)
                    Image(systemName: "lock.fill").font(.system(size: 28, weight: .bold)).foregroundStyle(.white)
                }
                Text("Focus Mode").font(.system(size: 28, weight: .bold, design: .rounded))
                Text("Block distracting apps while you study.").foregroundStyle(.secondary)
            }
            .padding(.top, 8)

            // Apps list
            VStack(alignment: .leading, spacing: 8) {
                Text("APPS TO BLOCK").font(.caption.bold()).foregroundStyle(.secondary)
                VStack(spacing: 0) {
                    if model.apps.isEmpty {
                        Text("No apps yet. Add one below!").foregroundStyle(.secondary).padding()
                    }
                    ForEach(model.apps) { app in
                        HStack(spacing: 10) {
                            Image(nsImage: model.icon(for: app)).resizable().frame(width: 28, height: 28)
                            Text(app.name).font(.system(size: 14, weight: .medium))
                            Spacer()
                            Button { model.remove(app) } label: {
                                Image(systemName: "xmark.circle.fill").foregroundStyle(.secondary)
                            }
                            .buttonStyle(.plain).help("Stop blocking \(app.name)")
                        }
                        .padding(.horizontal, 12).padding(.vertical, 8)
                        if app != model.apps.last { Divider().padding(.leading, 50) }
                    }
                }
                .background(RoundedRectangle(cornerRadius: 12).fill(Color(nsColor: .controlBackgroundColor)))
                .overlay(RoundedRectangle(cornerRadius: 12).stroke(Color.primary.opacity(0.08)))

                Button(action: pickApp) {
                    Label("Add an app", systemImage: "plus.circle.fill")
                }
                .buttonStyle(.borderless)
                .foregroundStyle(Color.focusPurple)
            }

            // Time picker
            VStack(alignment: .leading, spacing: 8) {
                Text("HOW LONG?").font(.caption.bold()).foregroundStyle(.secondary)
                HStack(spacing: 8) {
                    ForEach(presets, id: \.self) { m in
                        Button { model.minutes = m } label: {
                            Text("\(m) min")
                                .font(.system(size: 13, weight: .semibold))
                                .frame(maxWidth: .infinity).padding(.vertical, 8)
                                .background(RoundedRectangle(cornerRadius: 8)
                                    .fill(model.minutes == m ? AnyShapeStyle(focusGradient) : AnyShapeStyle(Color(nsColor: .controlBackgroundColor))))
                                .foregroundStyle(model.minutes == m ? .white : .primary)
                        }
                        .buttonStyle(.plain)
                    }
                }
                Stepper("Or pick your own: \(model.minutes) minutes", value: $model.minutes, in: 1...240)
                    .font(.system(size: 13))
            }

            Spacer()

            // Start button
            Button(action: model.start) {
                Text("Start Focusing")
                    .font(.system(size: 17, weight: .bold, design: .rounded))
                    .frame(maxWidth: .infinity).padding(.vertical, 14)
                    .background(RoundedRectangle(cornerRadius: 14).fill(focusGradient))
                    .foregroundStyle(.white)
                    .opacity(model.apps.isEmpty ? 0.4 : 1)
            }
            .buttonStyle(.plain)
            .disabled(model.apps.isEmpty)
            .keyboardShortcut(.defaultAction)
        }
        .padding(24)
    }

    func pickApp() {
        let panel = NSOpenPanel()
        panel.title = "Pick an app to block"
        panel.prompt = "Block It"
        panel.directoryURL = URL(fileURLWithPath: "/Applications")
        panel.allowedContentTypes = [.application]
        panel.allowsMultipleSelection = true
        if panel.runModal() == .OK { panel.urls.forEach(model.addApp) }
    }
}

// MARK: - While you're focusing

struct FocusingView: View {
    @ObservedObject var model: FocusModel
    @State private var confirmGiveUp = false

    var timeText: String { String(format: "%02d:%02d", model.secondsLeft / 60, model.secondsLeft % 60) }
    var progress: Double { 1 - Double(model.secondsLeft) / Double(max(model.totalSeconds, 1)) }

    var body: some View {
        VStack(spacing: 24) {
            Text("Stay focused! 📚").font(.system(size: 24, weight: .bold, design: .rounded)).padding(.top, 16)

            // Countdown circle
            ZStack {
                Circle().stroke(Color.primary.opacity(0.08), lineWidth: 16)
                Circle().trim(from: 0, to: progress)
                    .stroke(focusGradient, style: StrokeStyle(lineWidth: 16, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                    .animation(.linear(duration: 1), value: progress)
                VStack(spacing: 4) {
                    Text(timeText).font(.system(size: 52, weight: .bold, design: .rounded)).monospacedDigit()
                    Text("left").foregroundStyle(.secondary)
                }
            }
            .frame(width: 230, height: 230)

            // Blocked apps
            VStack(spacing: 8) {
                Text("BLOCKED RIGHT NOW").font(.caption.bold()).foregroundStyle(.secondary)
                HStack(spacing: 14) {
                    ForEach(model.apps) { app in
                        ZStack(alignment: .bottomTrailing) {
                            Image(nsImage: model.icon(for: app)).resizable().frame(width: 40, height: 40).saturation(0).opacity(0.6)
                            Image(systemName: "nosign").font(.system(size: 16, weight: .bold)).foregroundStyle(.red)
                                .background(Circle().fill(Color(nsColor: .windowBackgroundColor)))
                        }
                        .help(app.name)
                    }
                }
            }

            // Message when something got closed
            if let name = model.lastBlocked {
                HStack(spacing: 8) {
                    Image(systemName: "hand.raised.fill")
                    Text("Closed \(name). Back to studying!")
                }
                .font(.system(size: 13, weight: .semibold))
                .padding(.horizontal, 14).padding(.vertical, 8)
                .background(Capsule().fill(Color.focusPink.opacity(0.15)))
                .foregroundStyle(Color.focusPink)
                .id(model.blockedCount)
                .transition(.scale.combined(with: .opacity))
            }

            Spacer()

            Button("I give up 😔") { confirmGiveUp = true }
                .buttonStyle(.borderless).foregroundStyle(.secondary)
                .padding(.bottom, 8)
        }
        .padding(24)
        .animation(.spring(duration: 0.4), value: model.blockedCount)
        .alert("Are you sure?", isPresented: $confirmGiveUp) {
            Button("Keep going 💪", role: .cancel) {}
            Button("Stop focusing", role: .destructive) { model.stop(finished: false) }
        } message: {
            Text("You still have \(timeText) left. You're doing great!")
        }
    }
}

// MARK: - App setup

final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        !FocusModel.shared.isFocusing   // keep blocking even if you close the window
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        if !flag { sender.windows.first?.makeKeyAndOrderFront(nil) }
        return true
    }

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        guard FocusModel.shared.isFocusing else { return .terminateNow }
        let alert = NSAlert()
        alert.messageText = "Focus Mode is still on!"
        alert.informativeText = "If you quit now, your apps will be unblocked. Are you sure?"
        alert.addButton(withTitle: "Keep Focusing")
        alert.addButton(withTitle: "Quit Anyway")
        return alert.runModal() == .alertSecondButtonReturn ? .terminateNow : .terminateCancel
    }
}

@main
struct FocusModeApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) var delegate

    var body: some Scene {
        Window("Focus Mode", id: "main") {
            ContentView()
        }
        .windowResizability(.contentSize)
    }
}
