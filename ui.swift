// Auction: a small window for the auction tool, in place of settings.txt and the hotkey helper.
// You type the slot and prices here. Start (or the ' key while Roblox is in front) starts auction-lister with
// those values; Stop (or Backspace, handled inside the lister) ends it. It saves the values between launches.
// Build: see build-app.sh
import Cocoa

let listerURL = Bundle.main.executableURL!.deletingLastPathComponent().appendingPathComponent("auction-lister")
let store = UserDefaults.standard
let allowedMinutes = [15, 30, 60, 120]     // the only lengths the game has buttons for

// A click that lands on the box itself (its border or padding, or the first click into it) made macOS select the
// whole number. Here it only puts the cursor at the nearest spot.
final class NumberBox: NSTextField {
    override func mouseDown(with e: NSEvent) {
        if currentEditor() == nil { window?.makeFirstResponder(self) }
        guard let ed = currentEditor() as? NSTextView else { return super.mouseDown(with: e) }
        let onNumber = convert(e.locationInWindow, from: nil).x <= attributedStringValue.size().width + 4
        if e.clickCount >= 2 && onNumber {          // a double click on the number selects it
            ed.selectedRange = NSRange(location: 0, length: ed.string.count)
            return
        }
        let i = ed.characterIndexForInsertion(at: ed.convert(e.locationInWindow, from: nil))
        ed.selectedRange = NSRange(location: min(i, ed.string.count), length: 0)
    }
}

final class App: NSObject, NSApplicationDelegate, NSTextFieldDelegate, NSWindowDelegate {
    // The red X does the same as quitting (owner 2026-12-11).
    func windowShouldClose(_ sender: NSWindow) -> Bool { NSApp.terminate(nil); return false }


    var window: NSWindow!
    let slot = NumberBox(), start = NumberBox(), buy = NumberBox()
    let length = NumberBox()                 // minutes, typed: 15, 30, 60 or 120
    // On: the ' key starts it in Roblox. Off: nothing happens (and it stops if it is running).
    let onButton = NSButton(title: "On", target: nil, action: nil)
    let offButton = NSButton(title: "Off", target: nil, action: nil)
    var isOn = false
    // Start / Stop buttons work whether it is On or Off. On / Off only decides whether the ' key starts it.
    let startButton = NSButton(title: "Start", target: nil, action: nil)
    let stopButton = NSButton(title: "Stop", target: nil, action: nil)
    let status = NSTextField(labelWithString: "")
    var lister: Process?
    var started = false      // what the Start / Stop buttons show. Start always flips it, even with bad numbers.

    func applicationDidFinishLaunching(_ n: Notification) {
        store.register(defaults: ["slot": "2", "start": "600000", "buy": "800000", "minutes": 15, "power": false])
        slot.stringValue = store.string(forKey: "slot")!
        start.stringValue = store.string(forKey: "start")!
        buy.stringValue = store.string(forKey: "buy")!
        length.stringValue = String(store.integer(forKey: "minutes"))
        length.placeholderString = "15, 30, 60 or 120"
        isOn = store.bool(forKey: "power")
        buy.placeholderString = "0 = no buy now"
        for f in [slot, start, buy, length] { f.focusRingType = .none; f.delegate = self; f.widthAnchor.constraint(equalToConstant: 225).isActive = true; f.heightAnchor.constraint(equalToConstant: 24).isActive = true }
        onButton.target = self; onButton.action = #selector(turnOn)
        offButton.target = self; offButton.action = #selector(turnOff)
        onButton.keyEquivalent = "\r"
        startButton.target = self; startButton.action = #selector(startLister)
        stopButton.target = self; stopButton.action = #selector(stopLister)
        for b in [onButton, offButton, startButton, stopButton] { b.controlSize = .large }
        // everything 1.5x the normal size (owner 2026-12-11)
        // window 1.5x, text at the normal size (owner 2026-12-11)
        status.textColor = .secondaryLabelColor
        status.lineBreakMode = .byWordWrapping
        status.maximumNumberOfLines = 3
        status.preferredMaxLayoutWidth = 405

        func label(_ s: String) -> NSTextField { NSTextField(labelWithString: s) }
        let grid = NSGridView(views: [
            [label("Slot"), slot],
            [label("Starting price"), start],
            [label("Buy now price"), buy],
            [label("Minutes"), length],
        ])
        grid.column(at: 0).xPlacement = .trailing
        grid.rowSpacing = 12; grid.columnSpacing = 15
        let buttons = NSStackView(views: [onButton, offButton, startButton, stopButton])
        buttons.setCustomSpacing(30, after: offButton)
        buttons.spacing = 15
        let stack = NSStackView(views: [grid, buttons, status])
        stack.orientation = .vertical; stack.alignment = .leading; stack.spacing = 21
        stack.edgeInsets = NSEdgeInsets(top: 27, left: 30, bottom: 27, right: 30)

        window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 310, height: 290), styleMask: [.titled, .closable, .miniaturizable], backing: .buffered, defer: false)
        window.title = "Auction Macro"
        window.isReleasedWhenClosed = false
        window.delegate = self
        let menu = NSMenu(), item = NSMenuItem(), sub = NSMenu()
        sub.addItem(withTitle: "Quit Auction Macro", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        item.submenu = sub; menu.addItem(item); NSApp.mainMenu = menu
        window.contentView = stack
        grid.setContentHuggingPriority(.required, for: .vertical)
        grid.setContentHuggingPriority(.required, for: .horizontal)   // keep the rows at the left edge, not pushed right
        grid.column(at: 0).xPlacement = .leading
        grid.rowAlignment = .firstBaseline
        for i in 0..<grid.numberOfRows { grid.row(at: i).height = 36 }
        stack.widthAnchor.constraint(equalToConstant: 465).isActive = true
        stack.layoutSubtreeIfNeeded()
        window.setContentSize(stack.fittingSize)      // fit the window to the content, so no row stretches
        window.center()
        window.makeKeyAndOrderFront(nil)
        window.makeFirstResponder(nil)      // open with nothing selected (macOS would select the first box)
        NSApp.activate(ignoringOtherApps: true)

        // A double click in the empty space AFTER the number in a box does not select it all: the cursor goes to the
        // end. A double click on the number itself still selects it, as usual.
        NSEvent.addLocalMonitorForEvents(matching: .leftMouseDown) { [weak self] e in
            guard let self = self, e.clickCount >= 2, e.window === self.window else { return e }
            for box in [self.slot, self.start, self.buy, self.length] {
                let p = box.convert(e.locationInWindow, from: nil)
                if box.bounds.contains(p), p.x > box.attributedStringValue.size().width + 4 {     // only the empty space after the last digit counts as "the end" (text starts about 3 px in)
                    self.window.makeFirstResponder(box)
                    box.currentEditor()?.selectedRange = NSRange(location: box.stringValue.count, length: 0)
                    return nil
                }
            }
            return e
        }
        NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.willPowerOffNotification, object: nil, queue: .main) { [weak self] _ in self?.macIsShuttingDown = true }
        installTap()
        Timer.scheduledTimer(withTimeInterval: 0.3, repeats: true) { [weak self] _ in self?.refresh(); self?.keepTapAlive() }
        refresh()
    }

    func controlTextDidChange(_ n: Notification) {
        guard let f = n.object as? NSTextField else { return }
        let digits = f.stringValue.filter { $0.isASCII && $0.isNumber }
        if digits != f.stringValue { f.stringValue = digits }
        save()
    }
    @objc func save() {
        store.set(slot.stringValue, forKey: "slot")
        store.set(start.stringValue, forKey: "start")
        store.set(buy.stringValue, forKey: "buy")
        if let m = Int(length.stringValue) { store.set(m, forKey: "minutes") }
        store.set(isOn, forKey: "power")
    }
    var isRunning: Bool { lister?.isRunning ?? false }
    var problem: String? {
        guard let s = Int(slot.stringValue), s >= 1, s <= 60 else { return "Slot must be a number from 1 up." }
        guard let p = Int(start.stringValue), p > 0 else { return "Type a starting price." }
        if let b = Int(buy.stringValue), b > 0, b <= p { return "Buy now must be higher than the starting price (or 0)." }
        guard let m = Int(length.stringValue), allowedMinutes.contains(m) else { return "Minutes must be 15, 30, 60 or 120." }
        return nil
    }
    @objc func stopLister() { started = false; lister?.terminate(); lister = nil; refresh() }
    @objc func turnOn() { isOn = true; save(); refresh() }
    @objc func turnOff() { isOn = false; save(); refresh() }
    @objc func startLister() {
        if started { return }
        started = true
        refresh()
        if problem != nil { return }      // bad numbers: the buttons still switch, the macro just does not run (owner 2026-12-11)
        save()
        let p = Process()
        p.executableURL = listerURL
        p.arguments = ["--slot", slot.stringValue, "--start", start.stringValue,
                       "--buy", buy.stringValue.isEmpty ? "0" : buy.stringValue,
                       "--minutes", length.stringValue,
                       "--tries", "1000000000", "--max-minutes", "1000000000", "--wait", "1", "--no-log"]
        p.standardOutput = FileHandle.nullDevice
        p.standardError = FileHandle.nullDevice
        do { try p.run(); lister = p } catch { status.stringValue = "Could not start: \(error.localizedDescription)" }
        refresh()
    }

    func refresh() {
        let running = isRunning
        // the boxes stay usable while it runs (owner 2026-12-11); a change counts from the next Start
        onButton.isEnabled = !isOn
        offButton.isEnabled = isOn
        if let l = lister, !l.isRunning { lister = nil; started = false }     // the macro ended by itself (Backspace or a limit)
        startButton.isEnabled = !started
        stopButton.isEnabled = started
        // one fixed line of help, the same in every state (owner 2026-12-11)
        status.stringValue = "In Roblox, open the Auction House Sell tab, press ' or Start to start, Backspace or Stop to stop."
    }

    // the ' key while Roblox is in front
    func installTap() {
        let opts = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary
        _ = AXIsProcessTrustedWithOptions(opts)
        guard let tap = CGEvent.tapCreate(tap: .cgSessionEventTap, place: .headInsertEventTap, options: .listenOnly,
            eventsOfInterest: 1 << CGEventMask(CGEventType.keyDown.rawValue),
            callback: { _, _, event, _ in
                var n = 0
                var chars = [UniChar](repeating: 0, count: 4)
                event.keyboardGetUnicodeString(maxStringLength: 4, actualStringLength: &n, unicodeString: &chars)
                if n == 1, chars[0] == 39, event.getIntegerValueField(.keyboardEventAutorepeat) == 0,
                   NSWorkspace.shared.frontmostApplication?.bundleIdentifier == "com.roblox.RobloxPlayer" {
                    DispatchQueue.main.async { if theApp.isOn { theApp.startLister() } }
                }
                return Unmanaged.passUnretained(event)
            }, userInfo: nil) else { return }
        CFRunLoopAddSource(CFRunLoopGetMain(), CFMachPortCreateRunLoopSource(kCFAllocatorDefault, tap, 0), .commonModes)
        CGEvent.tapEnable(tap: tap, enable: true)
        keyTap = tap
    }
    var keyTap: CFMachPort?
    // macOS can switch a key listener off by itself; without this the ' key stops working until the app is reopened
    func keepTapAlive() {
        if let t = keyTap { if !CGEvent.tapIsEnabled(tap: t) { CGEvent.tapEnable(tap: t, enable: true) } }
        else if AXIsProcessTrusted() { installTap() }
    }
    // Closing the window does not quit (owner 2026-12-11): the ' key keeps working. Clicking the Dock icon shows the
    // window again. Quit with Command-Q or from the Dock.
    func applicationShouldTerminateAfterLastWindowClosed(_ s: NSApplication) -> Bool { false }
    func applicationShouldHandleReopen(_ s: NSApplication, hasVisibleWindows: Bool) -> Bool {
        NSApp.setActivationPolicy(.regular)
        window.makeKeyAndOrderFront(nil); NSApp.activate(ignoringOtherApps: true); return true
    }
    // Quitting while it is On does not really quit (owner 2026-12-11: the old helper kept working with nothing open).
    // The window and the Dock icon go away and the ' key keeps working. Opening the app again shows the window.
    // It quits for real when it is Off, or when the Mac logs out, restarts or shuts down.
    var macIsShuttingDown = false
    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        if !isOn || macIsShuttingDown { return .terminateNow }
        window.orderOut(nil)
        NSApp.setActivationPolicy(.accessory)
        return .terminateCancel
    }
    func applicationWillTerminate(_ n: Notification) { lister?.terminate() }
}

let theApp = App()
let application = NSApplication.shared
application.setActivationPolicy(.regular)
application.delegate = theApp
application.run()
