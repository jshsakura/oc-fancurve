import AppKit
import Combine
import FanCore
import SwiftUI

/// Text from Resources/<language>.lproj, following the system language.
func L(_ key: String) -> String { Bundle.main.localizedString(forKey: key, value: nil, table: nil) }

extension FanMode {
    var title: String { L("mode.\(rawValue)") }
    var symbol: String {
        switch self {
        case .auto: return "apple.logo"
        case .quiet: return "moon.fill"
        case .balanced: return "leaf.fill"
        case .cool: return "snowflake"
        case .max: return "wind"
        }
    }
}

func temperatureShare(_ t: Double) -> Double { min(max((t - 30) / 70, 0), 1) }

struct Sample { let temperature: Double; let level: Double }

@MainActor
final class Model: ObservableObject {
    @Published var status: Status?
    @Published var temperature: Double?
    @Published var rpm: Double?
    @Published var history: [Sample] = []
    @Published var conflict = false
    static let historyLength = 150
    private let hw = try? Hardware()
    private var range = 0.0...1.0
    private var timer: Timer?
    // App Nap would delay the check-ins that keep the daemon driving the fans.
    private let activity = ProcessInfo.processInfo.beginActivity(
        options: .userInitiatedAllowingIdleSystemSleep, reason: "fan control")

    var level: Double { min(max(((rpm ?? 0) - range.lowerBound) / (range.upperBound - range.lowerBound), 0), 1) }

    init() {
        if let r = try? hw?.range(0) { range = r }
        refresh()
        let t = Timer(timeInterval: 2, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.refresh() }
        }
        RunLoop.main.add(t, forMode: .common)
        timer = t
    }

    func refresh() {
        temperature = hw?.temperature()
        rpm = hw?.rpm(0)
        if let t = temperature, rpm != nil {
            history.append(Sample(temperature: t, level: level))
            if history.count > Self.historyLength { history.removeFirst() }
        }
        conflict = !NSRunningApplication.runningApplications(withBundleIdentifier: "com.crystalidea.macsfancontrol").isEmpty
        send(Request())
    }

    func select(_ m: FanMode) { send(Request(mode: m)) }

    func quit() {
        timer?.invalidate()
        _ = IPC.send(Request(release: true))
        NSApp.terminate(nil)
    }

    private func send(_ r: Request) {
        Task.detached {
            let s = IPC.send(r)
            await MainActor.run { self.status = s }
        }
    }
}

// MARK: menu bar

/// Wind drawn on whole pixel rows: the SF Symbol turns to mush at this size on a 1x display.
func drawWind(at origin: NSPoint) {
    func gust(_ x0: CGFloat, _ x1: CGFloat, _ y: CGFloat, _ r: CGFloat, up: Bool) {
        let p = NSBezierPath()
        p.lineWidth = 1.1
        p.lineCapStyle = .round
        p.move(to: NSPoint(x: origin.x + x0, y: origin.y + y))
        p.line(to: NSPoint(x: origin.x + x1, y: origin.y + y))
        p.appendArc(withCenter: NSPoint(x: origin.x + x1, y: origin.y + y + (up ? r : -r)), radius: r,
                    startAngle: up ? -90 : 90, endAngle: up ? 150 : -150, clockwise: !up)
        p.stroke()
    }
    NSColor.black.setStroke()
    gust(2, 7, 9.5, 2, up: true)
    gust(1, 12, 6.5, 2, up: true)
    gust(3, 8.5, 3.5, 1.5, up: false)
}

/// Wind icon and a small reading. A template image, so it follows the menu bar colour.
func menuBarImage(_ temperature: Double?) -> NSImage {
    let text = (temperature.map { "\(Int($0))°" } ?? "–") as NSString
    let attrs: [NSAttributedString.Key: Any] = [.font: NSFont.monospacedDigitSystemFont(ofSize: 10.5, weight: .medium)]
    let t = text.size(withAttributes: attrs), iconWidth = 17.0, h = 16.0
    let image = NSImage(size: NSSize(width: ceil(iconWidth + t.width), height: h), flipped: false) { _ in
        drawWind(at: NSPoint(x: 0, y: 1))
        text.draw(at: NSPoint(x: iconWidth, y: (h - t.height) / 2), withAttributes: attrs)
        return true
    }
    image.isTemplate = true
    image.accessibilityDescription = "\(text)C"
    return image
}

// MARK: panel

extension View {
    @ViewBuilder func glass(_ radius: CGFloat, tint: Color? = nil) -> some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        if #available(macOS 26, *) {
            glassEffect(.regular.tint(tint), in: shape)
        } else {
            background(tint ?? .clear, in: shape).background(.ultraThinMaterial, in: shape)
                .overlay(shape.strokeBorder(.white.opacity(0.18), lineWidth: 0.5))
        }
    }
}

struct Dial: View {
    let share: Double, value: String, unit: String, colors: [Color]
    var body: some View {
        ZStack {
            Circle().trim(from: 0, to: 0.75)
                .stroke(.primary.opacity(0.1), style: .init(lineWidth: 5, lineCap: .round))
                .rotationEffect(.degrees(135))
            Circle().trim(from: 0, to: 0.75 * min(max(share, 0.005), 1))
                .stroke(AngularGradient(colors: colors, center: .center, startAngle: .zero, endAngle: .degrees(270)),
                        style: .init(lineWidth: 5, lineCap: .round))
                .rotationEffect(.degrees(135))
                .shadow(color: colors.last!.opacity(0.45), radius: 4)
                .animation(.easeInOut(duration: 0.9), value: share)
            VStack(spacing: 1) {
                Text(value).font(.system(size: 17, weight: .medium, design: .rounded)).monospacedDigit()
                Text(unit).font(.system(size: 9, weight: .medium)).foregroundStyle(.secondary)
            }
        }
        .frame(width: 78, height: 78)
        .padding(12)
        .frame(maxWidth: .infinity)
        .glass(18)
    }
}

struct Graph: View {
    let samples: [Sample]
    private func line(_ size: CGSize, _ value: (Sample) -> Double) -> Path {
        let n = max(samples.count, 2)
        return Path { p in
            for (i, s) in samples.enumerated() {
                let pt = CGPoint(x: size.width * CGFloat(i) / CGFloat(n - 1),
                                 y: size.height * (1 - value(s)))
                if i == 0 { p.move(to: pt) } else { p.addLine(to: pt) }
            }
        }
    }
    var body: some View {
        VStack(spacing: 6) {
            GeometryReader { g in
                line(g.size) { temperatureShare($0.temperature) }
                    .stroke(.orange.opacity(0.9), style: .init(lineWidth: 1.2, lineJoin: .round))
                line(g.size) { $0.level }
                    .stroke(.cyan, style: .init(lineWidth: 1.8, lineCap: .round, lineJoin: .round))
            }.frame(height: 40)
            HStack(spacing: 5) {
                Circle().fill(.orange).frame(width: 5, height: 5); Text(L("graph.temperature"))
                Circle().fill(.cyan).frame(width: 5, height: 5).padding(.leading, 5); Text(L("graph.fan"))
                Spacer()
                Text(samples.count < Model.historyLength ? L("graph.sinceLaunch") : L("graph.last5"))
            }.font(.system(size: 9)).foregroundStyle(.secondary)
        }
        .padding(12)
        .glass(18)
    }
}

struct ModeBar: View {
    let selected: FanMode, select: (FanMode) -> Void
    var body: some View {
        HStack(spacing: 2) {
            ForEach(FanMode.allCases, id: \.self) { m in
                let on = m == selected
                Button { select(m) } label: {
                    VStack(spacing: 4) {
                        Image(systemName: m.symbol).font(.system(size: 12)).frame(height: 14)
                        Text(m.title).font(.system(size: 9.5, weight: on ? .semibold : .regular))
                    }
                    .foregroundStyle(on ? AnyShapeStyle(.primary) : AnyShapeStyle(.secondary))
                    .frame(maxWidth: .infinity).padding(.vertical, 7)
                    .background(.cyan.opacity(on ? 0.28 : 0), in: RoundedRectangle(cornerRadius: 13, style: .continuous))
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(on ? .isSelected : [])
            }
        }
        .padding(4)
        .glass(17)
        .animation(.easeOut(duration: 0.2), value: selected)
    }
}

struct UpdateButton: View {
    @ObservedObject var updater: Updater
    private var text: String {
        switch updater.state {
        case .idle: return "v\(updater.current)"
        case .checking: return L("update.checking")
        case .latest: return "v\(updater.current) · \(L("update.latest"))"
        case .available(let v): return String(format: L("update.available"), v)
        case .installing: return L("update.installing")
        case .failed: return "v\(updater.current) · \(L("update.failed"))"
        }
    }
    var body: some View {
        var available = false
        if case .available = updater.state { available = true }
        return Button {
            Task { if available { await updater.install() } else { await updater.check() } }
        } label: {
            Text(text).font(.system(size: 10, weight: available ? .semibold : .regular))
                .foregroundStyle(available ? AnyShapeStyle(.cyan) : AnyShapeStyle(.secondary))
                .contentShape(Rectangle())
        }.buttonStyle(.plain).help(L("update.help"))
    }
}

struct Panel: View {
    @ObservedObject var model: Model
    let updater: Updater

    private var notice: String? {
        if model.conflict { return L("notice.conflict") }
        guard let s = model.status else { return L("notice.noDaemon") }
        return s.error.map { String(format: L("notice.failed"), $0) }
    }

    var body: some View {
        VStack(spacing: 10) {
            HStack(spacing: 10) {
                Dial(share: model.temperature.map(temperatureShare) ?? 0,
                     value: model.temperature.map { "\(Int($0))" } ?? "--", unit: "°C", colors: [.yellow, .orange, .red])
                Dial(share: model.level, value: model.rpm.map { "\(Int($0))" } ?? "--", unit: "RPM", colors: [.mint, .cyan, .blue])
            }
            Graph(samples: model.history)
            if let s = model.status { ModeBar(selected: s.mode, select: model.select) }
            if let n = notice {
                Text(n).font(.system(size: 10)).foregroundStyle(.red).fixedSize(horizontal: false, vertical: true)
            }
            HStack {
                UpdateButton(updater: updater)
                Spacer()
                Button { model.quit() } label: {
                    Label(L("quit"), systemImage: "power").font(.system(size: 10)).foregroundStyle(.secondary)
                        .contentShape(Rectangle())
                }.buttonStyle(.plain).help(L("quit.help"))
            }.padding(.horizontal, 4)
        }
        .padding(12).frame(width: 264)
    }
}

/// A plain NSStatusItem rather than MenuBarExtra, which pads its label and can't be made narrower.
@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private let model = Model()
    private let updater = Updater()
    private let item = NSStatusBar.system.statusItem(withLength: 36)
    private let popover = NSPopover()
    private var updates: AnyCancellable?

    func applicationDidFinishLaunching(_: Notification) {
        let host = NSHostingController(rootView: Panel(model: model, updater: updater))
        updater.start()
        host.sizingOptions = .preferredContentSize
        popover.contentViewController = host
        popover.behavior = .transient
        item.button?.imagePosition = .imageOnly
        item.button?.target = self
        item.button?.action = #selector(toggle)
        updates = model.$temperature.sink { [weak self] t in
            let image = menuBarImage(t)
            self?.item.button?.image = image
            self?.item.length = image.size.width + 2
        }
    }

    @objc private func toggle() {
        guard let button = item.button else { return }
        if popover.isShown { popover.performClose(nil); return }
        NSApp.activate(ignoringOtherApps: true)
        popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
        popover.contentViewController?.view.window?.makeKey()
    }
}

@main
enum Main {
    @MainActor static func main() {
        // FanCurve --snapshot out.png: draw the menu bar image and panel to a file, to check the look.
        let a = CommandLine.arguments
        if a.count >= 3, a[1] == "--snapshot" { snapshot(to: a[2]); return }
        // FanCurve --update: check and install without the panel.
        if a.count == 2, a[1] == "--update" {
            Task {
                let u = Updater()
                await u.check()
                print("\(u.current): \(u.state)")
                if case .available = u.state { await u.install(); print(u.state == .failed ? "failed" : "installed") }
                exit(u.state == .failed ? 1 : 0)
            }
            RunLoop.main.run()
        }
        let delegate = AppDelegate()
        NSApplication.shared.delegate = delegate
        NSApplication.shared.setActivationPolicy(.accessory)
        withExtendedLifetime(delegate) { NSApplication.shared.run() }
    }
}

@MainActor
func snapshot(to path: String) {
    let model = Model(), updater = Updater()
    updater.start()
    RunLoop.main.run(until: Date() + 12)
    let host = NSHostingView(rootView: VStack(alignment: .leading, spacing: 0) {
        HStack {
            Image(nsImage: menuBarImage(model.temperature))
            Image(nsImage: menuBarImage(38))
            Image(nsImage: menuBarImage(95))
        }.padding(10)
        Panel(model: model, updater: updater)
    }
    .background(LinearGradient(colors: [.indigo.opacity(0.7), .teal.opacity(0.5)], startPoint: .top, endPoint: .bottom))
    .environment(\.colorScheme, .dark))
    host.frame.size = host.fittingSize
    let window = NSWindow(contentRect: host.frame, styleMask: .borderless, backing: .buffered, defer: false)
    window.contentView = host
    host.layoutSubtreeIfNeeded()
    RunLoop.main.run(until: Date() + 1)
    guard let rep = host.bitmapImageRepForCachingDisplay(in: host.bounds) else { return }
    host.cacheDisplay(in: host.bounds, to: rep)
    try? rep.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: path))
}
