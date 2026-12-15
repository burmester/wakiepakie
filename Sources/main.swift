import AppKit
import IOKit.pwr_mgt
import Carbon.HIToolbox
import IOKit.ps
import ServiceManagement

// MARK: - Håll vaken (samma mekanism som `caffeinate -i`)

final class Awake {
    private var assertionID: IOPMAssertionID = 0
    private(set) var isOn = false

    func set(_ on: Bool) {
        if on, !isOn {
            let result = IOPMAssertionCreateWithName(
                kIOPMAssertPreventUserIdleSystemSleep as CFString,
                IOPMAssertionLevel(kIOPMAssertionLevelOn),
                "Wakiepakie håller datorn vaken" as CFString,
                &assertionID)
            isOn = (result == kIOReturnSuccess)
        } else if !on, isOn {
            IOPMAssertionRelease(assertionID)
            assertionID = 0
            isOn = false
        }
    }
}

// MARK: - Släck skärmen

func sleepDisplay() {
    let p = Process()
    p.executableURL = URL(fileURLWithPath: "/usr/bin/pmset")
    p.arguments = ["displaysleepnow"]
    try? p.run()
}

// MARK: - Auto-släck: släcker skärmen när du varit inaktiv i N minuter

func idleSeconds() -> Double {
    CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: CGEventType(rawValue: ~0)!)
}

// MARK: - Batteri

/// Nivå i procent om datorn går på batteri just nu, annars nil (nätström eller stationär Mac).
func batteryPercentOnBattery() -> Int? {
    guard let info = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
          let list = IOPSCopyPowerSourcesList(info)?.takeRetainedValue() as? [CFTypeRef] else { return nil }
    for ps in list {
        guard let d = IOPSGetPowerSourceDescription(info, ps)?.takeUnretainedValue() as? [String: Any],
              d[kIOPSPowerSourceStateKey] as? String == kIOPSBatteryPowerValue,
              let cur = d[kIOPSCurrentCapacityKey] as? Int,
              let max = d[kIOPSMaxCapacityKey] as? Int, max > 0 else { continue }
        return cur * 100 / max
    }
    return nil
}

// MARK: - Stor knapp överst i menyn

final class ScreenOffButton: NSView {
    var onClick: (() -> Void)?
    private var hovering = false { didSet { needsDisplay = true } }
    private var pressed = false { didSet { needsDisplay = true } }

    init() {
        super.init(frame: NSRect(x: 0, y: 0, width: 280, height: 50))
        autoresizingMask = [.width]
        addTrackingArea(NSTrackingArea(rect: .zero, options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect],
                                       owner: self, userInfo: nil))
        setAccessibilityRole(.button)
        setAccessibilityLabel("Släck skärmen")
    }
    required init?(coder: NSCoder) { fatalError() }

    override func mouseEntered(with e: NSEvent) { hovering = true }
    override func mouseExited(with e: NSEvent) { hovering = false }
    override func mouseDown(with e: NSEvent) { pressed = true }
    override func mouseUp(with e: NSEvent) {
        pressed = false
        guard bounds.contains(convert(e.locationInWindow, from: nil)) else { return }
        enclosingMenuItem?.menu?.cancelTracking()
        DispatchQueue.main.async { [weak self] in self?.onClick?() }
    }

    override func draw(_ dirtyRect: NSRect) {
        let dark = effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
        // Vilande: genomskinlig platta med normal text. Hover: helt vit (mörk i ljust läge) platta med inverterad text.
        let base: NSColor = dark ? .white : NSColor(white: 0.1, alpha: 1)
        let inverse: NSColor = dark ? NSColor(white: 0.08, alpha: 1) : .white
        let lit = hovering || pressed
        let fill = lit ? base.withAlphaComponent(pressed ? 0.8 : 1) : base.withAlphaComponent(0.16)
        let fg: NSColor = lit ? inverse : base
        let r = bounds.insetBy(dx: 10, dy: 6)
        fill.setFill()
        NSBezierPath(roundedRect: r, xRadius: r.height / 2, yRadius: r.height / 2).fill()

        let font = NSFont.systemFont(ofSize: 14, weight: .semibold)
        let title = NSAttributedString(string: "Släck skärmen", attributes: [.font: font, .foregroundColor: fg])
        let hint = NSAttributedString(string: "⌃⌥⌘L", attributes: [
            .font: NSFont.systemFont(ofSize: 11, weight: .medium), .foregroundColor: fg.withAlphaComponent(0.55)])

        let symbol = NSImage(systemSymbolName: "moon.fill", accessibilityDescription: nil)!
            .withSymbolConfiguration(.init(pointSize: 14, weight: .semibold))!
        let tinted = NSImage(size: symbol.size, flipped: false) { rect in
            symbol.draw(in: rect); fg.setFill(); rect.fill(using: .sourceIn); return true
        }
        let x0 = r.minX + 18
        tinted.draw(in: NSRect(x: x0, y: r.midY - tinted.size.height / 2, width: tinted.size.width, height: tinted.size.height))
        title.draw(at: NSPoint(x: x0 + tinted.size.width + 8, y: r.midY - title.size().height / 2))
        hint.draw(at: NSPoint(x: r.maxX - 18 - hint.size().width, y: r.midY - hint.size().height / 2))
    }
}

// MARK: - Menyradsikon: månen med ring och prick (mallbild, färgas av systemet)

func menuBarIcon(awake: Bool) -> NSImage {
    let img = NSImage(size: NSSize(width: 18, height: 18), flipped: false) { _ in
        let a: CGFloat = awake ? 1 : 0.5
        NSColor.black.withAlphaComponent(a).setFill()
        NSColor.black.withAlphaComponent(a).setStroke()
        let c = NSPoint(x: 9, y: 9)

        // Ring med glipa uppe till höger (25°–55°)
        let ring = NSBezierPath()
        ring.appendArc(withCenter: c, radius: 7.3, startAngle: 55, endAngle: 385, clockwise: false)
        ring.lineWidth = 1.5
        ring.lineCapStyle = .round
        ring.stroke()

        // Måne: en cirkel med en förskjuten cirkel urklippt
        let moon = NSBezierPath(ovalIn: NSRect(x: 4.4, y: 4.4, width: 8.6, height: 8.6))
        moon.fill()
        NSGraphicsContext.current?.compositingOperation = .clear
        NSBezierPath(ovalIn: NSRect(x: 7.2, y: 7.2, width: 7.4, height: 7.4)).fill()
        NSGraphicsContext.current?.compositingOperation = .sourceOver

        // Pricken: visas när datorn hålls vaken
        if awake {
            let ang = 40 * CGFloat.pi / 180
            let p = NSPoint(x: c.x + 7.3 * cos(ang), y: c.y + 7.3 * sin(ang))
            NSBezierPath(ovalIn: NSRect(x: p.x - 1.4, y: p.y - 1.4, width: 2.8, height: 2.8)).fill()
        }
        return true
    }
    img.isTemplate = true
    return img
}

// MARK: - Global snabbtangent (⌃⌥⌘L)

var hotKeyAction: (() -> Void)?

func registerHotKey() {
    var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
    InstallEventHandler(GetApplicationEventTarget(), { _, _, _ in
        hotKeyAction?()
        return noErr
    }, 1, &spec, nil, nil)
    var ref: EventHotKeyRef?
    let id = EventHotKeyID(signature: OSType(0x57414B45), id: 1) // "WAKE"
    RegisterEventHotKey(UInt32(kVK_ANSI_L), UInt32(controlKey | optionKey | cmdKey), id,
                        GetApplicationEventTarget(), 0, &ref)
}

// MARK: - Menyrad

final class App: NSObject, NSApplicationDelegate, NSMenuDelegate {
    let awake = Awake()
    let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    let toggleItem = NSMenuItem(title: "", action: #selector(toggleAwake), keyEquivalent: "")
    let autoMenuItem = NSMenuItem(title: "Släck skärmen automatiskt", action: nil, keyEquivalent: "")
    let choices = [0, 1, 2, 5, 10, 15, 30] // minuter, 0 = av
    var autoMinutes = UserDefaults.standard.integer(forKey: "autoMinutes")
    let durationMenuItem = NSMenuItem(title: "Håll vaken i …", action: nil, keyEquivalent: "")
    let batteryMenuItem = NSMenuItem(title: "", action: nil, keyEquivalent: "")
    let loginItem = NSMenuItem(title: "Starta vid inloggning", action: #selector(toggleLogin), keyEquivalent: "")
    let durations = [0, 1, 2, 4, 8] // timmar, 0 = tills jag stänger av
    let batteryChoices = [0, 10, 20, 30] // procent, 0 = av
    var batteryPct = UserDefaults.standard.object(forKey: "batteryPct") as? Int ?? 20
    var awakeUntil: Date?
    var durationChoice = 0 // senast valda tidsgräns i timmar, 0 = ingen
    var wasLow = false
    var sleptForThisIdle = false
    var timer: Timer?

    func applicationDidFinishLaunching(_ n: Notification) {
        awake.set(true) // vaken från start, annars är appen meningslös
        let menu = NSMenu()
        let button = ScreenOffButton()
        button.onClick = { [weak self] in self?.screenOff() }
        let off = NSMenuItem()
        off.view = button
        menu.addItem(off)
        menu.addItem(.separator())
        toggleItem.target = self
        menu.addItem(toggleItem)
        let dsub = NSMenu()
        for h in durations {
            let it = NSMenuItem(title: h == 0 ? "Tills jag stänger av" : "\(h) \(h == 1 ? "timme" : "timmar")",
                                action: #selector(pickDuration(_:)), keyEquivalent: "")
            it.target = self
            it.tag = h
            dsub.addItem(it)
        }
        durationMenuItem.submenu = dsub
        menu.addItem(durationMenuItem)
        let sub = NSMenu()
        for m in choices {
            let it = NSMenuItem(title: m == 0 ? "Av" : "efter \(m) min utan aktivitet",
                                action: #selector(pickAuto(_:)), keyEquivalent: "")
            it.target = self
            it.tag = m
            sub.addItem(it)
        }
        autoMenuItem.submenu = sub
        menu.addItem(autoMenuItem)
        let bsub = NSMenu()
        for b in batteryChoices {
            let it = NSMenuItem(title: b == 0 ? "Av" : "under \(b) % på batteri",
                                action: #selector(pickBattery(_:)), keyEquivalent: "")
            it.target = self
            it.tag = b
            bsub.addItem(it)
        }
        batteryMenuItem.submenu = bsub
        menu.addItem(batteryMenuItem)
        menu.addItem(.separator())
        loginItem.target = self
        menu.addItem(loginItem)
        menu.addItem(.separator())
        menu.addItem(NSMenuItem(title: "Avsluta", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q"))
        menu.delegate = self
        item.menu = menu
        hotKeyAction = { [weak self] in self?.screenOff() }
        registerHotKey()
        refresh()
        timer = Timer.scheduledTimer(withTimeInterval: 5, repeats: true) { [weak self] _ in self?.tick() }
    }

    // Släcker en gång per inaktivitetsperiod; återställs när du rör musen/tangentbordet.
    func tick() {
        // Tidsgräns för håll-vaken
        if let until = awakeUntil, Date() >= until {
            awakeUntil = nil; durationChoice = 0
            awake.set(false)
            refresh()
        }
        // Batterivakt: slå av håll-vaken när nivån korsar gränsen nedåt
        let low = isBatteryLow()
        if low, !wasLow, awake.isOn {
            awakeUntil = nil; durationChoice = 0
            awake.set(false)
            NSSound.beep()
            refresh()
        }
        wasLow = low

        guard autoMinutes > 0 else { sleptForThisIdle = false; return }
        let idle = idleSeconds()
        if idle < 5 { sleptForThisIdle = false }
        else if idle >= Double(autoMinutes * 60), !sleptForThisIdle {
            sleptForThisIdle = true
            screenOff()
        }
    }

    @objc func pickAuto(_ sender: NSMenuItem) {
        autoMinutes = sender.tag
        UserDefaults.standard.set(autoMinutes, forKey: "autoMinutes")
        sleptForThisIdle = false
        refresh()
    }

    func isBatteryLow() -> Bool {
        guard batteryPct > 0, let pct = batteryPercentOnBattery() else { return false }
        return pct <= batteryPct
    }

    func menuNeedsUpdate(_ menu: NSMenu) { refresh() }

    @objc func pickDuration(_ sender: NSMenuItem) {
        awake.set(true)
        durationChoice = sender.tag
        awakeUntil = sender.tag == 0 ? nil : Date().addingTimeInterval(Double(sender.tag) * 3600)
        refresh()
    }

    @objc func pickBattery(_ sender: NSMenuItem) {
        batteryPct = sender.tag
        UserDefaults.standard.set(batteryPct, forKey: "batteryPct")
        wasLow = isBatteryLow()
        refresh()
    }

    @objc func toggleLogin() {
        do {
            if SMAppService.mainApp.status == .enabled { try SMAppService.mainApp.unregister() }
            else { try SMAppService.mainApp.register() }
        } catch {
            let a = NSAlert()
            a.messageText = "Kunde inte ändra inloggningsobjekt"
            a.informativeText = "\(error.localizedDescription)\n\nFlytta appen till Program och försök igen."
            a.runModal()
        }
        refresh()
    }

    func applicationWillTerminate(_ n: Notification) { awake.set(false) }

    func refresh() {
        toggleItem.state = awake.isOn ? .on : .off
        if awake.isOn, let until = awakeUntil {
            let mins = max(1, Int(until.timeIntervalSinceNow / 60) + 1)
            toggleItem.title = "Håller datorn vaken (\(mins / 60) t \(mins % 60) min kvar)"
        } else {
            toggleItem.title = awake.isOn ? "Håller datorn vaken" : "Låt datorn sova som vanligt"
        }
        durationMenuItem.submenu?.items.forEach {
            $0.state = (awake.isOn && $0.tag == durationChoice) ? .on : .off
        }
        batteryMenuItem.title = batteryPct == 0 ? "Batterivakt: av" : "Batterivakt: under \(batteryPct) %"
        batteryMenuItem.submenu?.items.forEach { $0.state = $0.tag == batteryPct ? .on : .off }
        loginItem.state = SMAppService.mainApp.status == .enabled ? .on : .off
        autoMenuItem.title = autoMinutes == 0 ? "Släck skärmen automatiskt: av" : "Släck skärmen automatiskt: \(autoMinutes) min"
        autoMenuItem.submenu?.items.forEach { $0.state = $0.tag == autoMinutes ? .on : .off }
        item.button?.image = menuBarIcon(awake: awake.isOn)
    }

    @objc func toggleAwake() { awakeUntil = nil; durationChoice = 0; awake.set(!awake.isOn); refresh() }

    // Skärmen släcks, men datorn måste vara vaken, så Claude kan köra vidare.
    @objc func screenOff() {
        if !isBatteryLow() { awake.set(true) } // låg batterinivå: lämna datorn i fred
        refresh()
        sleepDisplay()
    }
}

let app = NSApplication.shared
app.setActivationPolicy(.accessory)
let delegate = App()
app.delegate = delegate
app.run()
