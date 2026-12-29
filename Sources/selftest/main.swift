import FanCore
import Foundation

var failed = 0
func check(_ ok: Bool, _ what: String) { print(ok ? "ok   \(what)" : "FAIL \(what)"); if !ok { failed += 1 } }

for m in FanMode.allCases where m != .auto {
    let v = stride(from: 0.0, through: 120, by: 0.5).map { m.level(at: $0)! }
    check(zip(v, v.dropFirst()).allSatisfy { $0 <= $1 }, "\(m) never slows as it heats up")
    check(v.allSatisfy { (0...1).contains($0) }, "\(m) stays in range")
    check(m.level(at: 95) == 1, "\(m) is flat out at 95°C")
}
check(FanMode.auto.level(at: 90) == nil, "auto gives no level")

// Drive the governor with synthetic loads, one step per second.
func run(_ temps: [Double], _ mode: FanMode = .cool) -> [Double] {
    var g = Governor()
    return temps.map { g.step(temperature: $0, mode: mode)! }
}
let idle = [Double](repeating: 48, count: 60)
let burst = run(idle + [85, 85] + idle)
check(burst.max()! - burst[59] < 0.05, "a 2s spike barely moves the fan (+\(Int((burst.max()! - burst[59]) * 100))%)")
let load = run(idle + [Double](repeating: 84, count: 60))
check(load[59 + 45] > 0.9, "sustained load is answered within 45s (\(Int(load[104] * 100))%)")
check(zip(load, load.dropFirst()).allSatisfy { $1 - $0 <= 0.0301 }, "ramps up at most 3%/s")
let hot = run(idle + [Double](repeating: 96, count: 15))
check(hot.last! > 0.9, "a hot die gets full cooling within 15s (\(Int(hot.last! * 100))%)")
let cooling = run([Double](repeating: 84, count: 90) + idle + idle + idle)
check(zip(cooling.dropFirst(90), cooling.dropFirst(91)).allSatisfy { $0 >= $1 && $0 - $1 <= 0.0101 }, "spins down smoothly, at most 1%/s")
check(abs(cooling.last! - FanMode.cool.level(at: 51)!) < 0.03, "settles back to idle speed")
let noisy = run((0..<300).map { 68 + 4 * sin(Double($0) * 1.7) }).suffix(200)
check(noisy.max()! - noisy.min()! < 0.03, "±4°C sensor noise moves the fan < 3%")
var off = Governor()
check(off.step(temperature: 60, mode: .auto) == nil, "auto leaves the fan alone")
check((try? JSONDecoder().decode(Request.self, from: Data(#"{"mode":"F0Tg"}"#.utf8))) == nil, "unknown mode rejected")

check(Version("v1.10.0")! > Version("1.9.9")!, "versions compare numerically")
check(Version("1.2.0-3-gabc")! == Version("v1.2.0")!, "dev builds count as their base version")
check(Version("latest") == nil && Version("1.2") == nil && Version("1.x.0") == nil, "bad versions rejected")

// CI machines have no fans: --no-hardware stops here.
if !CommandLine.arguments.contains("--no-hardware") { do {
    let hw = try Hardware()
    print("     sensors \(hw.sensors), \(hw.temperature() ?? -1)°C, \(try hw.range(0)), \(hw.rpm(0) ?? -1) rpm")
    check(hw.temperature() != nil, "live temperature")
    if getuid() != 0 {
        check((try? hw.setTarget(0, rpm: hw.rpm(0) ?? 4000)) == nil, "unprivileged write refused")
    }
} catch { check(false, "\(error)") } }
exit(failed == 0 ? 0 : 1)
