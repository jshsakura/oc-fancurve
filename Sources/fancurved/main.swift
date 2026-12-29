import FanCore
import Foundation
import IOKit.pwr_mgt
import SystemConfiguration

// fancurved            root daemon: runs the curve and serves the menu bar app
// fancurved --dry-run  same loop, prints decisions, writes nothing (no root needed)
// fancurved --restore  hand all fans back to macOS and exit

setvbuf(stdout, nil, _IOLBF, 0)
func log(_ s: String) { print("\(ISO8601DateFormatter().string(from: Date())) \(s)") }
func die(_ s: String) -> Never { log("fatal: \(s)"); exit(1) }

let args = CommandLine.arguments
let dryRun = args.contains("--dry-run")

final class Daemon {
    let queue = DispatchQueue(label: "fancurved")
    let hw: Hardware
    let configURL = URL(fileURLWithPath: "/Library/Application Support/FanCurve/mode")
    var mode: FanMode = .cool
    var governor = Governor()
    var temperature: Double?
    var target: Double?
    var asleep = false
    /// The fans are only driven while an app keeps checking in; quit or crash hands them back.
    static let lease = 15.0
    var lastSeen: TimeInterval? = dryRun ? .infinity : nil
    var controlling = false
    var badReads = 0
    var lastError: String?
    var timer: DispatchSourceTimer?
    var signals: [DispatchSourceSignal] = []
    var rootPort: io_connect_t = 0

    init() throws {
        hw = try Hardware()
        guard hw.fanCount > 0 else { die("no fans") }
        guard !hw.sensors.isEmpty else { die("no die temperature sensors") }
        if let s = try? String(contentsOf: configURL, encoding: .utf8), let m = FanMode(rawValue: s) { mode = m }
    }

    func restore() {
        target = nil
        controlling = false
        governor = Governor()
        guard !dryRun else { return }
        for f in 0..<hw.fanCount {
            do { try hw.setManual(f, false) } catch { lastError = "\(error)"; log("restore fan \(f): \(error)") }
        }
    }

    func tick() {
        guard !asleep else { return }
        guard let seen = lastSeen, ProcessInfo.processInfo.systemUptime - seen < Self.lease else {
            if controlling { log("app gone, fans back to auto"); restore() }
            return
        }
        temperature = hw.temperature()
        guard let t = temperature else {
            // Blind: let macOS drive rather than hold a stale speed.
            badReads += 1
            if badReads == 5 { log("no temperature, restoring auto"); restore() }
            return
        }
        badReads = 0
        do {
            let r0 = try hw.range(0)
            let current = ((hw.rpm(0) ?? 0) - r0.lowerBound) / (r0.upperBound - r0.lowerBound)
            guard let level = governor.step(temperature: t, mode: mode, current: current) else { return }
            controlling = true
            for f in 0..<hw.fanCount {
                let r = try hw.range(f)
                let rpm = r.lowerBound + (r.upperBound - r.lowerBound) * level
                if f == 0 { target = rpm }
                if dryRun { log(String(format: "%.1f°C -> %.0f rpm (now %.0f)", t, rpm, hw.rpm(f) ?? 0)); continue }
                // Re-assert each tick: sleep or another tool can drop manual mode.
                if try !hw.isManual(f) { try hw.setManual(f, true) }
                try hw.setTarget(f, rpm: rpm)
            }
            lastError = nil
        } catch {
            if lastError == nil { log("\(error)") }
            restore()
            lastError = "\(error)"
        }
    }

    // MARK: requests

    func handle(_ r: Request) -> Status {
        if r.release == true {
            lastSeen = nil
            log("app quit, fans back to auto")
            restore()
        } else {
            lastSeen = ProcessInfo.processInfo.systemUptime
        }
        if let m = r.mode, m != mode {
            mode = m
            log("mode \(m.rawValue)")
            if !dryRun {
                try? FileManager.default.createDirectory(at: configURL.deletingLastPathComponent(), withIntermediateDirectories: true)
                do { try m.rawValue.write(to: configURL, atomically: true, encoding: .utf8) } catch { log("save: \(error)") }
            }
            lastError = nil
            if m == .auto { restore() } else { tick() }
        }
        return Status(mode: mode, temperature: temperature, rpm: (0..<hw.fanCount).compactMap(hw.rpm),
                      target: target, error: lastError)
    }

    // MARK: lifecycle

    func watchSleep() {
        var port: IONotificationPortRef?
        var notifier: io_object_t = 0
        rootPort = IORegisterForSystemPower(Unmanaged.passUnretained(self).toOpaque(), &port, { ctx, _, type, arg in
            let d = Unmanaged<Daemon>.fromOpaque(ctx!).takeUnretainedValue()
            switch type {
            case 0xe0000270: // kIOMessageCanSystemSleep
                IOAllowPowerChange(d.rootPort, Int(bitPattern: arg))
            case 0xe0000280: // kIOMessageSystemWillSleep
                d.asleep = true
                d.restore()
                IOAllowPowerChange(d.rootPort, Int(bitPattern: arg))
            case 0xe0000300: // kIOMessageSystemHasPoweredOn
                d.asleep = false
            default: break
            }
        }, &notifier)
        guard rootPort != 0, let port else { log("no sleep notifications"); return }
        IONotificationPortSetDispatchQueue(port, queue)
    }

    func run() {
        for s in [SIGTERM, SIGINT] {
            signal(s, SIG_IGN)
            let src = DispatchSource.makeSignalSource(signal: s, queue: queue)
            src.setEventHandler { self.restore(); log("stopped, fans back to auto"); exit(0) }
            src.resume()
            signals.append(src)
        }
        watchSleep()
        log("fans \(hw.fanCount), \(hw.sensors.count) sensors, mode \(mode.rawValue)\(dryRun ? ", dry run" : "")")
        let t = DispatchSource.makeTimerSource(queue: queue)
        t.schedule(deadline: .now(), repeating: 1)
        t.setEventHandler { self.tick() }
        queue.sync { restore() }
        t.resume()
        timer = t
    }
}

if !dryRun && getuid() != 0 { die("must run as root (or use --dry-run)") }
let daemon: Daemon
do { daemon = try Daemon() } catch { die("\(error)") }
if args.contains("--restore") {
    daemon.restore()
    exit(daemon.lastError == nil ? 0 : 1)
}
daemon.run()
let path = dryRun ? "/tmp/fancurve-dry-\(getuid()).sock" : IPC.socketPath
let failure = IPC.serve(path: path, allow: { uid in
    var console: uid_t = 0
    let user = SCDynamicStoreCopyConsoleUser(nil, &console, nil)
    return uid == 0 || (user != nil && uid == console) || (dryRun && uid == getuid())
}, handle: { r in daemon.queue.sync { daemon.handle(r) } })
daemon.queue.sync { daemon.restore() }
die(failure)
