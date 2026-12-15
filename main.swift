// auction-lister: puts ONE item up in the game's Auction House (Sell tab), again and again, until it gets in.
//
// Why: the auction house is often full. The game then says "THE AUCTION HOUSE IS FULL RIGHT NOW - NOTHING WAS
// PUT UP", takes no fee, and clears the form. This tool repeats the same five steps a person does, slowly:
//   1. click the item          2. type the starting price     3. type the buy now price
//   4. pick how long           5. press the big button, then press it again ("TAP AGAIN TO PUT IT UP")
//
// It only uses the mouse and keyboard, like a hand would.
//
// DEFAULT = BLIND (owner 2026-12-11: no screenshots). It takes no pictures of the screen and reads nothing.
// It just repeats the clicks. So it cannot tell when the item got in or whether the Auction House window is
// still open: it keeps going until you move the mouse, or the try / time limit is reached.
//
// With --check it takes screenshots (kept on this Mac only) and reads them to check itself:
//   - the item shown on the right must look exactly like the one from the first try (ref-item.png)
//   - the two price boxes must read exactly the numbers asked for
//   - it only tries again when it reads the word FULL in the game's message
// Anything it does not recognise makes it STOP, not guess.
//
// (owner 2026-12-11) It works only while Roblox is the front app: another app in front PAUSES it.
// It ENDS when you press Backspace. Also at the try limit, the time limit, or after waiting --wait minutes.
// Moving the mouse does not stop it.
//
// Layout: made for Roblox full screen on a 1920 x 1080 screen (positions measured 2026-12-11).
// Build:  ./build.sh          Run:  ./auction-lister --start 200000 --buy 500000 --slot 7 --minutes 15
// The app that starts it needs Accessibility and Screen Recording permission (Privacy & Security).

import Cocoa
import Vision

// ---------- settings ----------
var startPrice = "200000"
var buyNow = "500000"       // "" = no buy now
var slot = 7                // which square in the grid, counted left to right, top to bottom (6 per row)
var minutes = 15            // 15, 30, 60 or 120
var maxTries = 150
var maxRunMinutes = 45.0
var restMin = 0.03, restMax = 0.08
var spamSeconds = 1.0        // blind mode: how long to spam the big button (--spam to change)
var blindWait = 1.5         // blind mode: seconds to wait after the second press (--after to change)   // pause between tries, seconds
var once = false            // do a single try, then stop
var selectOnly = false      // only click the item and save what it looks like, press nothing else
var newRef = false          // forget the saved item picture and take a new one
var switchedOn = true     // settings.txt: on=off makes the tool do nothing when started
var check = false           // --check: take screenshots and read them (off = blind, no screenshots at all)

var args = Array(CommandLine.arguments.dropFirst())
func take(_ name: String) -> String? {
    guard let i = args.firstIndex(of: name), i + 1 < args.count else { return nil }
    return args[i + 1]
}
// settings.txt next to the tool (slot, start, buy, minutes). Read fresh at every start; arguments win over it.
// slot = which square, counted left to right, top to bottom, 6 per row. buy=none means no buy now.
if let text = try? String(contentsOf: URL(fileURLWithPath: CommandLine.arguments[0]).deletingLastPathComponent().appendingPathComponent("settings.txt")) {
    for line in text.split(separator: "\n") {
        let kv = line.split(separator: "=", maxSplits: 1).map { $0.trimmingCharacters(in: .whitespaces) }
        if kv.count == 1 {   // a line that is just "on" or "off"
            if kv[0].lowercased() == "off" { switchedOn = false }
            if kv[0].lowercased() == "on" { switchedOn = true }
            continue
        }
        guard kv.count == 2 else { continue }
        let digitsOnly = String(kv[1].filter { $0.isNumber })   // "200,000" or "200 000" also work
        switch kv[0].lowercased() {
        case "slot": if let n = Int(digitsOnly), n >= 1 { slot = n }
        case "start": if !digitsOnly.isEmpty { startPrice = digitsOnly }
        case "buy": buyNow = (Int(digitsOnly) ?? 0) == 0 ? "" : digitsOnly
        case "minutes": if let n = Int(digitsOnly) { minutes = n }
        case "on", "power", "running": switchedOn = !["off", "no", "0", "false"].contains(kv[1].lowercased())
        default: break
        }
    }
}
if let v = take("--start") { startPrice = v }
if let v = take("--buy") { buyNow = (Int(v) ?? 0) == 0 ? "" : v }
if let v = take("--slot"), let n = Int(v) { slot = n }
if let v = take("--minutes"), let n = Int(v) { minutes = n }
if let v = take("--spam"), let n = Double(v) { spamSeconds = n }
if let v = take("--after"), let n = Double(v) { blindWait = n }
if let v = take("--tries"), let n = Int(v) { maxTries = n }
var reopenOnly = false      // --reopen-only: close and open the Auction House once, list nothing
if args.contains("--reopen-only") { reopenOnly = true; args.removeAll { $0 == "--reopen-only" } }
if let v = take("--max-minutes"), let n = Double(v) { maxRunMinutes = n }
once = args.contains("--once")
selectOnly = args.contains("--select-only")
newRef = args.contains("--new-ref")
check = args.contains("--check") || selectOnly

let folder = URL(fileURLWithPath: CommandLine.arguments[0]).deletingLastPathComponent()
let refURL = folder.appendingPathComponent("ref-item.png")
let logURL = folder.appendingPathComponent("run.log")
let shotURL = folder.appendingPathComponent("last-screen.png")

// ---------- where things are (screen points, 1920 x 1080) ----------
let screenW = 1920, screenH = 1080
// Other screen sizes (owner 2026-12-11, asked for 1440p): every position below was measured on 1920 x 1080, and
// each click is stretched to the real screen size. 2560 x 1440 gives 1.333. NOT tested on a real 1440p screen:
// it assumes the game draws its window in the same proportions there.
let mainBounds = CGDisplayBounds(CGMainDisplayID())
let scaleX = mainBounds.width / CGFloat(screenW), scaleY = mainBounds.height / CGFloat(screenH)
func onScreen(_ p: CGPoint) -> CGPoint { CGPoint(x: p.x * scaleX, y: p.y * scaleY) }
func slotPoint(_ n: Int) -> CGPoint {
    let c = (n - 1) % 6, r = (n - 1) / 6
    return CGPoint(x: 267 + 138 * c, y: 338 + Int(138.5 * Double(r)))
}
let startBox = CGPoint(x: 1250, y: 522)
let buyBox = CGPoint(x: 1250, y: 600)
let noBuyButton = CGPoint(x: 1530, y: 600)   // "NO BUY NOW", right of the buy box. Position is a guess, not checked in the game.
let durations: [Int: CGPoint] = [15: CGPoint(x: 1295, y: 663), 30: CGPoint(x: 1385, y: 663),
                                 60: CGPoint(x: 1475, y: 663), 120: CGPoint(x: 1565, y: 663)]
let bigButton = CGPoint(x: 1396, y: 919)
let emptySpot = CGPoint(x: 1400, y: 425)          // nothing to press here: clicking it leaves a text box
// rectangles read from the screen (x, y, w, h)
let previewRect = CGRect(x: 1092, y: 256, width: 420, height: 122)   // item picture, name and stats
let startRect = CGRect(x: 1094, y: 492, width: 316, height: 60)
let buyRect = CGRect(x: 1094, y: 570, width: 316, height: 60)
let buttonRect = CGRect(x: 1094, y: 884, width: 606, height: 76)
let messageRect = CGRect(x: 380, y: 846, width: 1340, height: 44)    // where the red message shows
let auctionsRect = CGRect(x: 1080, y: 846, width: 400, height: 28)   // "YOUR AUCTIONS: 0 / 1"
let titleRect = CGRect(x: 620, y: 40, width: 680, height: 60)        // "AUCTION HOUSE"
let buttonSample = CGPoint(x: 1112, y: 900)        // a plain spot of the big button, left of its words

// ---------- log ----------
let stamp = DateFormatter()
stamp.dateFormat = "HH:mm:ss"
func log(_ s: String) {
    let line = "\(stamp.string(from: Date())) \(s)\n"
    FileHandle.standardOutput.write(line.data(using: .utf8)!)
    if CommandLine.arguments.contains("--no-log") { return }   // the window app uses this: no log file
    if let h = try? FileHandle(forWritingTo: logURL) {
        h.seekToEndOfFile(); h.write(line.data(using: .utf8)!); try? h.close()
    } else {
        try? line.data(using: .utf8)!.write(to: logURL)
    }
}
func finish(_ why: String, sound: String = "Glass", code: Int32 = 0) -> Never {
    log("STOP: \(why)")
    // no sound at the end (owner 2026-12-11)
    exit(code)
}

// ---------- waiting (keeps macOS telling us which app is in front) ----------
func rnd(_ a: Double, _ b: Double) -> Double { Double.random(in: a...b) }
var stopKeyPressed = false   // set when YOU press Backspace (the tool's own Backspaces are tagged and ignored)
// macOS runs this tool at low priority, so normal sleeps took about 0.1 s each however short (measured 2026-12-11).
// Short waits therefore spin instead of sleeping.
func nap(_ micro: UInt32) { let end = CFAbsoluteTimeGetCurrent() + Double(micro) / 1_000_000; while CFAbsoluteTimeGetCurrent() < end {} }
func pause(_ seconds: Double) {
    let end = CFAbsoluteTimeGetCurrent() + seconds
    if seconds > 0.3 { RunLoop.current.run(until: Date().addingTimeInterval(seconds - 0.2)) }
    while CFAbsoluteTimeGetCurrent() < end { CFRunLoopRunInMode(.defaultMode, 0, true) }
    if stopKeyPressed { finish("you pressed Backspace, so I stopped.", sound: "Tink") }
}

// ---------- safety checks before every action ----------
var lastPut = CGEvent(source: nil)?.location ?? .zero   // where this tool last left the pointer
func pointer() -> CGPoint { CGEvent(source: nil)?.location ?? .zero }
struct LeftRoblox: Error { let front: String }
func frontApp() -> String { NSWorkspace.shared.frontmostApplication?.bundleIdentifier ?? "?" }
func guardUser() throws {
    // another app in front (you switched away): drop this try and wait for you to come back
    if frontApp() != "com.roblox.RobloxPlayer" { throw LeftRoblox(front: frontApp()) }
    if stopKeyPressed { finish("you pressed Backspace, so I stopped.", sound: "Tink") }
}

// ---------- mouse and keyboard ----------
let src = CGEventSource(stateID: .hidSystemState)
let ownTag: Int64 = 0xA11C   // marks key presses made by this tool
// listen for a real Backspace (key 51) from the keyboard: that is the off switch
let stopTap = CGEvent.tapCreate(tap: .cgSessionEventTap, place: .headInsertEventTap, options: .listenOnly,
    eventsOfInterest: 1 << CGEventMask(CGEventType.keyDown.rawValue),
    callback: { _, _, event, _ in
        if event.getIntegerValueField(.keyboardEventKeycode) == 51 && event.getIntegerValueField(.eventSourceUserData) != ownTag {
            stopKeyPressed = true
        }
        return Unmanaged.passUnretained(event)
    }, userInfo: nil)
if let t = stopTap {
    CFRunLoopAddSource(CFRunLoopGetCurrent(), CFMachPortCreateRunLoopSource(kCFAllocatorDefault, t, 0), .commonModes)
    CGEvent.tapEnable(tap: t, enable: true)
}
func post(_ type: CGEventType, _ at: CGPoint) {
    guard let e = CGEvent(mouseEventSource: src, mouseType: type, mouseCursorPosition: at, mouseButton: .left) else { return }
    e.flags = []
    if type != .mouseMoved { e.setIntegerValueField(.mouseEventClickState, value: 1) }
    e.post(tap: .cghidEventTap)
}
func moveTo(_ target: CGPoint) throws {
    try guardUser()
    let from = pointer()
    let steps = Int.random(in: 2...3)
    for i in 1...steps {
        let t = Double(i) / Double(steps)
        let ease = t * t * (3 - 2 * t)
        let p = CGPoint(x: from.x + (target.x - from.x) * ease, y: from.y + (target.y - from.y) * ease)
        post(.mouseMoved, p)
        lastPut = p
        nap(UInt32(rnd(4000, 7000)))
    }
    post(.mouseMoved, target)
    lastPut = target
    pause(rnd(0.02, 0.03))
}
func click(_ at: CGPoint, spread: CGFloat = 7) throws {
    let at = onScreen(at), spread = spread * min(scaleX, scaleY)
    let target = CGPoint(x: at.x + CGFloat.random(in: -spread...spread), y: at.y + CGFloat.random(in: -spread...spread))
    try moveTo(target)
    try guardUser()
    post(.leftMouseDown, target)
    nap(UInt32(rnd(15000, 25000)))
    post(.leftMouseUp, target)
    pause(rnd(0.04, 0.06))
}
let digitKeys: [Character: CGKeyCode] = ["0": 29, "1": 18, "2": 19, "3": 20, "4": 21, "5": 23, "6": 22, "7": 26, "8": 28, "9": 25]
func key(_ code: CGKeyCode, command: Bool = false) throws {
    try guardUser()
    for down in [true, false] {
        guard let e = CGEvent(keyboardEventSource: src, virtualKey: code, keyDown: down) else { continue }
        e.flags = command ? .maskCommand : []
        e.setIntegerValueField(.eventSourceUserData, value: ownTag)
        e.post(tap: .cghidEventTap)
        nap(UInt32(rnd(18000, 24000)))      // held longer than one game frame, or the game misses the key
    }
}
// Double click a text box: the game selects all the text in it, so typing replaces it (owner 2026-12-11).
func doubleClick(_ at: CGPoint, spread: CGFloat = 7) throws {
    let at = onScreen(at), spread = spread * min(scaleX, scaleY)
    let target = CGPoint(x: at.x + CGFloat.random(in: -spread...spread), y: at.y + CGFloat.random(in: -spread...spread))
    try moveTo(target)
    for n in 1...2 {
        try guardUser()
        for type in [CGEventType.leftMouseDown, .leftMouseUp] {
            guard let e = CGEvent(mouseEventSource: src, mouseType: type, mouseCursorPosition: target, mouseButton: .left) else { continue }
            e.flags = []
            e.setIntegerValueField(.mouseEventClickState, value: Int64(n))
            e.post(tap: .cghidEventTap)
            nap(UInt32(rnd(18000, 24000)))
        }
        nap(UInt32(rnd(30000, 45000)))
    }
    pause(rnd(0.05, 0.07))
}
func typeNumber(_ s: String) throws {
    for ch in s { if let k = digitKeys[ch] { try key(k) } }
    pause(rnd(0.03, 0.05))
}

// ---------- reading the screen ----------
struct Screen {
    let cg: CGImage
    let data: [UInt8]
    let w: Int, h: Int
    func rgb(_ x: Int, _ y: Int) -> (Int, Int, Int) {
        let i = (y * w + x) * 4
        return (Int(data[i]), Int(data[i + 1]), Int(data[i + 2]))
    }
}
func grab() -> Screen {
    let p = Process()
    p.executableURL = URL(fileURLWithPath: "/usr/sbin/screencapture")
    p.arguments = ["-x", "-t", "png", shotURL.path]
    try? p.run(); p.waitUntilExit()
    guard let d = try? Data(contentsOf: shotURL), let rep = NSBitmapImageRep(data: d), let cg = rep.cgImage else {
        finish("could not take a picture of the screen (Screen Recording permission?)", sound: "Basso", code: 2)
    }
    if cg.width != screenW || cg.height != screenH {
        finish("the screen is \(cg.width) x \(cg.height), this tool was measured for \(screenW) x \(screenH).", sound: "Basso", code: 2)
    }
    var buf = [UInt8](repeating: 0, count: cg.width * cg.height * 4)
    let ctx = CGContext(data: &buf, width: cg.width, height: cg.height, bitsPerComponent: 8, bytesPerRow: cg.width * 4,
                        space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    ctx.draw(cg, in: CGRect(x: 0, y: 0, width: cg.width, height: cg.height))
    return Screen(cg: cg, data: buf, w: cg.width, h: cg.height)
}
func read(_ s: Screen, _ r: CGRect, enlarge: Int = 1) -> String {
    guard var crop = s.cg.cropping(to: r) else { return "" }
    if enlarge > 1 {   // small pixel text reads better when blown up with hard edges
        let w = crop.width * enlarge, h = crop.height * enlarge
        if let ctx = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0,
                               space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) {
            ctx.interpolationQuality = .none
            ctx.draw(crop, in: CGRect(x: 0, y: 0, width: w, height: h))
            if let big = ctx.makeImage() { crop = big }
        }
    }
    let req = VNRecognizeTextRequest()
    req.recognitionLevel = .accurate
    req.usesLanguageCorrection = false
    try? VNImageRequestHandler(cgImage: crop, options: [:]).perform([req])
    // left to right, top to bottom
    let found = (req.results ?? []).sorted {
        abs($0.boundingBox.midY - $1.boundingBox.midY) > 0.25 ? $0.boundingBox.midY > $1.boundingBox.midY : $0.boundingBox.minX < $1.boundingBox.minX
    }
    return found.compactMap { $0.topCandidates(1).first?.string }.joined(separator: " ").uppercased()
}
func digits(_ s: String) -> String { String(s.filter { $0.isNumber }) }
func saysFull(_ msg: String) -> Bool { msg.contains("FULL") || msg.contains("NOTHING WAS PUT") }
// "YOUR AUCTIONS: 0 / 1" -> (0, 1). nil when it can't be read for sure.
func auctionCount(_ text: String) -> (Int, Int)? {
    guard let at = text.range(of: "AUCTIONS") else { return nil }
    let fixed = text[at.upperBound...].replacingOccurrences(of: "O", with: "0").replacingOccurrences(of: "I", with: "1").replacingOccurrences(of: "L", with: "1")
    let rest = fixed.filter { $0.isNumber || $0 == "/" }
    let parts = rest.split(separator: "/")
    guard parts.count == 2, let a = Int(parts[0]), let b = Int(parts[1]), b >= 1, b <= 20, a <= 20 else { return nil }
    return (a, b)
}

enum Button: String { case grey, yellow, orange, other }
func buttonState(_ s: Screen) -> Button {
    let (r, g, b) = s.rgb(Int(buttonSample.x), Int(buttonSample.y))
    if abs(r - g) < 30 && r < 160 { return .grey }                      // "PICK SOMETHING" / "SET A PRICE"
    if r > 170 && b < 130 { return Double(g) / Double(r) > 0.68 ? .yellow : .orange }   // "START AT ..." / "TAP AGAIN ..."
    return .other
}
func buttonColour(_ s: Screen) -> String { let c = s.rgb(Int(buttonSample.x), Int(buttonSample.y)); return "\(c.0),\(c.1),\(c.2)" }
func isYellow(_ s: Screen, _ p: CGPoint) -> Bool {
    let (r, g, b) = s.rgb(Int(p.x), Int(p.y))
    return r > 170 && g > 120 && b < 130
}

// the item picture + name + stats on the right, compared pixel by pixel with the saved one
func previewPixels(_ s: Screen) -> [UInt8] {
    var out = [UInt8]()
    out.reserveCapacity(Int(previewRect.width * previewRect.height) * 3)
    for y in Int(previewRect.minY)..<Int(previewRect.maxY) {
        for x in Int(previewRect.minX)..<Int(previewRect.maxX) {
            let c = s.rgb(x, y)
            out.append(UInt8(c.0)); out.append(UInt8(c.1)); out.append(UInt8(c.2))
        }
    }
    return out
}
func slotPixels(_ s: Screen) -> [UInt8] {   // the middle of the item's square in the grid
    let c = slotPoint(slot)
    var out = [UInt8]()
    for y in Int(c.y) - 38..<Int(c.y) + 38 {
        for x in Int(c.x) - 38..<Int(c.x) + 38 {
            let p = s.rgb(x, y)
            out.append(UInt8(p.0)); out.append(UInt8(p.1)); out.append(UInt8(p.2))
        }
    }
    return out
}
func difference(_ a: [UInt8], _ b: [UInt8]) -> Double {
    guard a.count == b.count, !a.isEmpty else { return 255 }
    var total = 0
    for i in 0..<a.count { total += abs(Int(a[i]) - Int(b[i])) }
    return Double(total) / Double(a.count)
}
func savePreview(_ s: Screen) {
    guard let crop = s.cg.cropping(to: previewRect) else { return }
    let rep = NSBitmapImageRep(cgImage: crop)
    try? rep.representation(using: .png, properties: [:])?.write(to: refURL)
}
func loadRef() -> [UInt8]? {
    guard let d = try? Data(contentsOf: refURL), let rep = NSBitmapImageRep(data: d), let cg = rep.cgImage,
          cg.width == Int(previewRect.width), cg.height == Int(previewRect.height) else { return nil }
    var buf = [UInt8](repeating: 0, count: cg.width * cg.height * 4)
    let ctx = CGContext(data: &buf, width: cg.width, height: cg.height, bitsPerComponent: 8, bytesPerRow: cg.width * 4,
                        space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    ctx.draw(cg, in: CGRect(x: 0, y: 0, width: cg.width, height: cg.height))
    var out = [UInt8](); out.reserveCapacity(cg.width * cg.height * 3)
    for i in 0..<(cg.width * cg.height) { out.append(buf[i * 4]); out.append(buf[i * 4 + 1]); out.append(buf[i * 4 + 2]) }
    return out
}

// ---------- start ----------
guard AXIsProcessTrusted() else { finish("no Accessibility permission for the app that started me.", sound: "Basso", code: 2) }
guard let durationPoint = durations[minutes] else { finish("--minutes must be 15, 30, 60 or 120.", sound: "Basso", code: 2) }
if newRef { try? FileManager.default.removeItem(at: refURL) }
var ref = loadRef()
var refName = ""

if !switchedOn { log("settings.txt says on=off, so I did nothing."); exit(0) }
log(check ? "mode: checking (takes screenshots)" : "mode: blind (no screenshots)")
log("---- start: slot \(slot), start \(startPrice), buy now \(buyNow.isEmpty ? "none" : buyNow), \(minutes) min, up to \(maxTries) tries or \(Int(maxRunMinutes)) minutes ----")

// It does not pull Roblox to the front. It waits (up to --wait minutes) until Roblox is the front app AND the
// mouse has not moved for 3 seconds, then begins. So: go to the game, let go of the mouse, and it starts.
if NSRunningApplication.runningApplications(withBundleIdentifier: "com.roblox.RobloxPlayer").isEmpty {
    finish("Roblox is not running.", sound: "Basso", code: 2)
}
var waitMinutes = 5.0
if let v = take("--wait"), let n = Double(v) { waitMinutes = n }
func waitUntilReady(_ what: String) {
    log(what)
    let waitStart = Date()
    while frontApp() != "com.roblox.RobloxPlayer" {
        if Date().timeIntervalSince(waitStart) > waitMinutes * 60 { finish("waited \(Int(waitMinutes)) minutes and Roblox was never in front.", sound: "Tink") }
        pause(0.25)
    }
    pause(0.8)
    lastPut = pointer()
}
if stopTap == nil { finish("could not listen for the Backspace key (permission).", sound: "Basso", code: 2) }
waitUntilReady("waiting for Roblox to be in front")
log("starting")

let began = Date()
var tries = 0

// Every 15 minutes: close the Auction House and open it again on the Sell tab (the game's servers reset sometimes).
// Positions checked in the game on 2026-12-12 (1920x1080).
var reopenMinutes = 15.0
var lastReopen = Date()
let closeButton = CGPoint(x: 1727, y: 88)       // red X, top right of the Auction House
let moreButton = CGPoint(x: 74, y: 778)         // MORE, in the left column
let auctionTile = CGPoint(x: 789, y: 707)       // AUCTION HOUSE, inside MORE
let sellTab = CGPoint(x: 504, y: 189)
func reopenAuction() throws {
    try click(closeButton, spread: 8);  pause(rnd(1.0, 1.3))
    try click(moreButton, spread: 12);  pause(rnd(1.0, 1.3))
    try click(auctionTile, spread: 25); pause(rnd(1.2, 1.5))
    try click(sellTab, spread: 15);     pause(rnd(1.0, 1.3))
}
var unsure = 0      // tries in a row that ended without a clear answer

// BLIND try: no screenshot, nothing is read. Click, type, press twice, wait for the form to clear.
func blindTry() throws -> String {
    try click(slotPoint(slot), spread: 14)
    try doubleClick(startBox, spread: 18)
    try typeNumber(startPrice)
    if !buyNow.isEmpty {
        try doubleClick(buyBox, spread: 18)
        try typeNumber(buyNow)
    } else {
        try click(noBuyButton, spread: 10)
    }
    try click(durationPoint, spread: 10)     // also leaves the text box, which is what sets the price
    // two presses, close together (owner 2026-12-11: double click, not spam)
    try click(bigButton, spread: 30)
    pause(rnd(0.12, 0.16))
    try guardUser()
    let at = pointer()
    post(.leftMouseDown, at)
    nap(UInt32(rnd(15000, 25000)))
    post(.leftMouseUp, at)
    if blindWait > 0 { pause(blindWait) }    // the game answers and clears the form (seen between 0.9 and 2.4 s)
    return "pressed"
}

func oneTry() throws -> String {   // "full", "unsure", or never returns (finish)
    var s = grab()
    let title = read(s, titleRect)
    if !title.contains("AUCTION") { finish("the Auction House window is not open (I read: \"\(title)\").", sound: "Tink") }

    // already one auction up? then there is nothing to do
    let mine = read(s, auctionsRect, enlarge: 3)
    if let (have, most) = auctionCount(mine), have >= most { finish("it reads \"\(mine)\": your auction slots are already used.") }

    // 1. the item
    let slotBefore = slotPixels(s)
    var shown = previewPixels(s)
    if ref == nil || difference(shown, ref!) > 2.0 {
        try click(slotPoint(slot), spread: 14)
        pause(rnd(0.35, 0.6))
        s = grab()
        shown = previewPixels(s)
    }
    let name = read(s, CGRect(x: 1220, y: 256, width: 300, height: 30))
    if ref == nil {
        savePreview(s)
        ref = shown
        refName = name
        log("saved what the item looks like: \"\(name)\" -> ref-item.png")
    } else {
        let d = difference(shown, ref!)
        if d > 2.0 {
            finish("square \(slot) does not show the same item any more (it reads \"\(name)\", difference \(String(format: "%.1f", d))). It may have been put up, or the bag changed. Nothing was listed in this try.")
        }
    }
    if selectOnly { finish("select only: picked \"\(name)\" and stopped.") }

    // 2. starting price
    try doubleClick(startBox, spread: 18)
    try typeNumber(startPrice)
    // 3. buy now
    if !buyNow.isEmpty {
        try doubleClick(buyBox, spread: 18)
        try typeNumber(buyNow)
    } else {
        try click(noBuyButton, spread: 10)
    }
    try click(emptySpot, spread: 20)        // leave the text box
    // 4. how long
    s = grab()
    if !isYellow(s, CGPoint(x: durationPoint.x - 26, y: durationPoint.y - 12)) {
        try click(durationPoint, spread: 10)
        s = grab()
    }

    // check everything before pressing
    let readStart = digits(read(s, startRect)), readBuy = digits(read(s, buyRect))
    let state = buttonState(s)
    let label = read(s, buttonRect)
    log("check: start box \"\(readStart)\", buy box \"\(readBuy)\", button \(state.rawValue) (\(buttonColour(s))) \"\(label)\"")
    if readStart != startPrice || (!buyNow.isEmpty && readBuy != buyNow) {
        return "unsure-prices"
    }
    if state != .yellow { return "unsure-button" }
    if difference(previewPixels(s), ref!) > 2.0 { finish("the item on the right changed before pressing. Nothing was listed.") }

    // 5. press, then press again
    try click(bigButton, spread: 40)
    pause(rnd(0.35, 0.6))
    s = grab()
    let second = buttonState(s)
    let secondLabel = read(s, buttonRect)
    log("after first press: button \(second.rawValue) (\(buttonColour(s))) \"\(secondLabel)\"")
    if second == .grey {
        // the game already answered (the form was cleared)
        let msg = read(s, messageRect)
        if saysFull(msg) { return "full" }
        return "unsure-after-first"
    }
    if second != .orange && !secondLabel.contains("AGAIN") { return "unsure-after-first" }
    try click(bigButton, spread: 40)

    // wait for the game's answer (the form clears, and a red message shows for a moment)
    var sawMessage = ""
    var greyPolls = 0
    for _ in 0..<12 {
        pause(0.3)
        s = grab()
        let msg = read(s, messageRect)
        if saysFull(msg) { return "full" }
        if !msg.isEmpty { sawMessage = msg }
        if buttonState(s) == .grey { greyPolls += 1; if greyPolls >= 5 { break } }
    }
    // No "full" message was read (another game message can cover it). Wait for that to pass, then look at
    // the counter and at the item's square: still 0 auctions and the item still in its square = not listed.
    var mineAfter = ""
    var count: (Int, Int)? = nil
    for _ in 0..<10 {
        mineAfter = read(s, auctionsRect, enlarge: 3)
        count = auctionCount(mineAfter)
        if count != nil { break }
        pause(0.6)
        s = grab()
    }
    let slotChange = difference(slotPixels(s), slotBefore)
    log("no FULL message read. button \(buttonState(s).rawValue), message \"\(sawMessage)\", auctions \"\(mineAfter)\", square changed by \(String(format: "%.1f", slotChange))")
    if let (have, most) = count, have >= most { finish("LISTED. It now reads \"\(mineAfter)\".", sound: "Hero") }
    if slotChange > 6.0 { finish("the item is no longer in square \(slot): it was probably put up. Check MY AUCTIONS.", sound: "Hero") }
    if buttonState(s) == .grey { return "not listed" }
    return "unsure-answer"
}

if reopenOnly {
    do { try reopenAuction() } catch { finish("stopped before it finished.", sound: "Tink") }
    finish("closed and opened the Auction House once.")
}

while true {
    if tries >= maxTries { finish("reached \(maxTries) tries without getting in.") }
    if Date().timeIntervalSince(began) > maxRunMinutes * 60 { finish("ran for \(Int(maxRunMinutes)) minutes without getting in.") }
    tries += 1
    var result = ""
    do {
        if reopenMinutes > 0 && Date().timeIntervalSince(lastReopen) >= reopenMinutes * 60 {
            try reopenAuction()
            lastReopen = Date()
            log("closed and opened the Auction House again")
        }
        result = check ? try oneTry() : try blindTry()
    } catch let e as LeftRoblox {
        tries -= 1
        waitUntilReady("paused: \(e.front) is in front. It carries on when Roblox is in front again.")
        log("resuming")
        continue
    } catch { finish("unexpected error: \(error)", sound: "Basso") }
    log("try \(tries): \(result)")
    if result == "full" || result == "not listed" || result == "pressed" {
        unsure = 0
    } else {
        unsure += 1
        if unsure >= 2 { finish("two tries in a row ended without a clear answer (\(result)). Look at last-screen.png.", sound: "Basso") }
    }
    if once { finish("one try done (\(result)).") }
    pause(rnd(restMin, restMax))
}
