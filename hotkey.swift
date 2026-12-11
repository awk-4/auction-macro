// auction-hotkey: waits in the background. When Roblox is the front app and you press the ' key,
// it starts ./auction-lister (unless one is already running). Backspace ends the lister (that part is in the lister).
// It only checks "is this the ' key and is Roblox in front?". It saves and sends nothing.
// Build: swiftc -O hotkey.swift -o auction-hotkey     Stop: pkill -x auction-hotkey
import Cocoa

let folder = URL(fileURLWithPath: CommandLine.arguments[0]).deletingLastPathComponent()
let lister = folder.appendingPathComponent("auction-lister")
var running: Process? = nil

func startLister() {
    if let p = running, p.isRunning { return }
    let p = Process()
    p.executableURL = lister
    p.arguments = ["--tries", "300", "--max-minutes", "45", "--wait", "1"]
    p.standardOutput = FileHandle.nullDevice
    p.standardError = FileHandle.nullDevice
    try? p.run()
    running = p
}

let tap = CGEvent.tapCreate(tap: .cgSessionEventTap, place: .headInsertEventTap, options: .listenOnly,
    eventsOfInterest: 1 << CGEventMask(CGEventType.keyDown.rawValue),
    callback: { _, _, event, _ in
        var n = 0
        var chars = [UniChar](repeating: 0, count: 4)
        event.keyboardGetUnicodeString(maxStringLength: 4, actualStringLength: &n, unicodeString: &chars)
        if n == 1, chars[0] == 39,                                                        // the character ' on any keyboard layout
           event.getIntegerValueField(.keyboardEventAutorepeat) == 0,
           NSWorkspace.shared.frontmostApplication?.bundleIdentifier == "com.roblox.RobloxPlayer" {
            startLister()
        }
        return Unmanaged.passUnretained(event)
    }, userInfo: nil)
guard let tap = tap else { print("no permission to listen for keys"); exit(2) }
CFRunLoopAddSource(CFRunLoopGetCurrent(), CFMachPortCreateRunLoopSource(kCFAllocatorDefault, tap, 0), .commonModes)
CGEvent.tapEnable(tap: tap, enable: true)
print("ready")
setvbuf(stdout, nil, _IONBF, 0)
RunLoop.current.run()
