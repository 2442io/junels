// Kleine App für den Prüflauf des Belvin Helfers. Protokolliert, was wirklich ankommt.
// Aufruf „TestApp taste“: tippt ein x wie ein Mensch (ohne Belvins Markierung). „TestApp maus“: zeigt, wo die Maus steht.
import AppKit

let args = CommandLine.arguments
if args.count > 1 && args[1] == "taste" {
  for down in [true, false] { CGEvent(keyboardEventSource: nil, virtualKey: 7, keyDown: down)?.post(tap: .cghidEventTap) }
  usleep(100_000)
  exit(0)
}
if args.count > 1 && args[1] == "maus" {
  if args.count > 3 { CGWarpMouseCursorPosition(CGPoint(x: Double(args[2])!, y: Double(args[3])!)); usleep(200_000) }
  let p = CGEvent(source: nil)!.location
  print("\(Int(p.x.rounded())) \(Int(p.y.rounded()))")
  exit(0)
}

if args.count > 3 && args[1] == "klick" {
  let p = CGPoint(x: Double(args[2])!, y: Double(args[3])!)
  for t in [CGEventType.mouseMoved, .leftMouseDown, .leftMouseUp] { CGEvent(mouseEventSource: nil, mouseType: t, mouseCursorPosition: p, mouseButton: .left)?.post(tap: .cghidEventTap); usleep(60_000) }
  exit(0)
}
if args.count > 1 && args[1] == "schreib" {
  for ch in Array("hallo".utf16) + [0] {
    for down in [true, false] {
      let e = CGEvent(keyboardEventSource: nil, virtualKey: ch == 0 ? 36 : 0, keyDown: down)
      if ch != 0 { e?.keyboardSetUnicodeString(stringLength: 1, unicodeString: [ch]) }
      e?.post(tap: .cghidEventTap)
      usleep(30_000)
    }
  }
  exit(0)
}
if args.count > 1 && args[1] == "schirm" { // Breite, Höhe, untere und rechte Kante des sichtbaren Bereichs (von oben links)
  let s = NSScreen.main!
  print("\(Int(s.frame.width)) \(Int(s.frame.height)) \(Int(s.frame.height - s.visibleFrame.minY)) \(Int(s.visibleFrame.maxX))")
  exit(0)
}

let logPath = ProcessInfo.processInfo.environment["LOG"] ?? "/tmp/testapp.log"
func log(_ s: String) {
  let h = FileHandle(forWritingAtPath: logPath) ?? { FileManager.default.createFile(atPath: logPath, contents: nil); return FileHandle(forWritingAtPath: logPath)! }()
  h.seekToEndOfFile()
  h.write((s + "\n").data(using: .utf8)!)
  h.closeFile()
}

/// Knopf, der sich nur mit der Maus drücken lässt (kein „Drücken“ über die Bedienungshilfen).
final class MouseOnly: NSView {
  override func draw(_ r: NSRect) { NSColor.systemBlue.setFill(); bounds.fill() }
  override func mouseDown(with e: NSEvent) { log("nurmaus \(e.clickCount)"); needsDisplay = true; note.stringValue = "Maus \(Date().timeIntervalSince1970)" }
  override func isAccessibilityElement() -> Bool { true }
  override func accessibilityRole() -> NSAccessibility.Role? { .button }
  override func accessibilityLabel() -> String? { "Nurmaus" }
}

/// Fläche ohne jede Beschriftung: nur am Bild zu erkennen.
final class Picture: NSView {
  var on = false
  override func draw(_ r: NSRect) { (on ? NSColor.systemGreen : NSColor.systemOrange).setFill(); bounds.fill() }
  override func mouseDown(with e: NSEvent) { log("bild"); on.toggle(); needsDisplay = true }
  override func isAccessibilityElement() -> Bool { false }
}

let note = NSTextField(labelWithString: "Bereit")
final class Main: NSObject, NSApplicationDelegate {
  var win: NSWindow!
  var second: NSWindow?
  var n = 0
  let status = NSTextField(labelWithString: "Stand 0")
  let count = NSButton(title: "Zählen", target: nil, action: nil)
  let check = NSButton(checkboxWithTitle: "Summen", target: nil, action: nil)
  var sources: [DispatchSourceSignal] = []

  func add(_ v: NSView, _ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat = 30) {
    v.frame = NSRect(x: x, y: y, width: w, height: h)
    win.contentView!.addSubview(v)
  }

  @objc func counted() { n += 1; status.stringValue = "Stand \(n)"; log("\(count.title.lowercased()) \(n)") }
  @objc func dead() { log("tot") }
  @objc func open() {
    log("fenster")
    let w = NSWindow(contentRect: NSRect(x: 320, y: 320, width: 260, height: 120), styleMask: [.titled], backing: .buffered, defer: false)
    w.title = "Zweites"
    w.isReleasedWhenClosed = false
    w.makeKeyAndOrderFront(nil)
    second = w
  }

  func on(_ sig: Int32, _ f: @escaping () -> Void) {
    signal(sig, SIG_IGN)
    let s = DispatchSource.makeSignalSource(signal: sig, queue: .main)
    s.setEventHandler(handler: f)
    s.resume()
    sources.append(s)
  }

  func applicationDidFinishLaunching(_ x: Notification) {
    win = NSWindow(contentRect: NSRect(x: 200, y: 200, width: 520, height: 420), styleMask: [.titled], backing: .buffered, defer: false)
    win.title = "Testfenster"
    add(status, 20, 370, 200); add(note, 240, 370, 260)
    count.target = self; count.action = #selector(counted); count.bezelStyle = .rounded
    add(count, 20, 320, 120)
    let d = NSButton(title: "Tot", target: self, action: #selector(dead)); d.bezelStyle = .rounded
    add(d, 160, 320, 120)
    let o = NSButton(title: "Fenster auf", target: self, action: #selector(open)); o.bezelStyle = .rounded
    add(o, 300, 320, 120)
    add(check, 20, 280, 160)
    let f = NSTextField(string: ""); f.placeholderString = "Name"
    add(f, 20, 230, 380, 24)
    add(MouseOnly(), 20, 150, 120, 50)
    let pic = Picture()
    add(pic, 20, 30, 160, 80)
    on(SIGWINCH) { pic.on.toggle(); pic.needsDisplay = true }
    win.makeKeyAndOrderFront(nil)
    NSApp.activate(ignoringOtherApps: true)
    // USR1: aus „Zählen“ wird „Löschen“ · USR2: Knopf wandert · HUP: zweites Fenster zu
    on(SIGUSR1) { self.count.title = self.count.title == "Zählen" ? "Löschen" : "Zählen" }
    on(SIGUSR2) { self.count.setFrameOrigin(NSPoint(x: 300, y: 270)) }
    on(SIGHUP) { self.second?.orderOut(nil); self.second = nil; self.win.makeKeyAndOrderFront(nil) }
    log("bereit")
  }
}
let app = NSApplication.shared
app.setActivationPolicy(.regular)
let m = Main()
app.delegate = m
app.run()
