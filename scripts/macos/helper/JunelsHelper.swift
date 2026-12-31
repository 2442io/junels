// Belvin Helfer – bedient den Mac für Belvin (Computer Use): Fenster lesen, klicken, tippen, Tasten, Bildschirmfoto.
// Läuft OHNE Sandbox als eigenes Programm, damit Belvin selbst in der Sandbox bleiben kann.
// Nur Belvin darf ihn benutzen: lokale Verbindung (127.0.0.1) mit geheimem Schlüssel, den Belvin beim Start übergibt.
// Endet, wenn Belvin endet, auf Befehl „quit“ oder nach 30 Minuten ohne Auftrag (nicht, solange Belvin über den Fenstern schwebt).
// Esc (während Belvin steuert) bricht ab: danach lehnt der Helfer 15 Sekunden lang jede Aktion ab.
// Vor jeder Aktion wird das Ziel neu geprüft (gleiches Fenster, gleicher Knopf, nichts darüber), danach, ob sich etwas getan hat.
// Knöpfe werden möglichst direkt gedrückt – ohne deine Maus. Sonst wird sie kurz ausgeliehen und zurückgestellt. Tippst du, wartet Belvin.

import AppKit
import ApplicationServices
import Carbon
import Foundation
import Network
import ScreenCaptureKit
import Security
import CommonCrypto

// ------------------------------------------------------------------ Start
// Belvin (Sandbox) kann keine Startparameter übergeben – es öffnet stattdessen
// junels-helfer://start?port=…&token=…&parent=… mit diesem Programm. Angenommen wird das nur von Belvin selbst:
// Absender-Prozess (bzw. „parent“) muss die Kennung io.t24.offlineAgent haben und mit demselben Zertifikat signiert sein.

var port: UInt16 = 0
var token = ""
var parentPid: pid_t = 0

/// SHA-1 des eigenen Signatur-Zertifikats (gleiches Zertifikat wie Belvin).
func ownLeafHash() -> String? {
  var me: SecCode?
  guard SecCodeCopySelf([], &me) == errSecSuccess, let code = me else { return nil }
  var stat: SecStaticCode?
  guard SecCodeCopyStaticCode(code, [], &stat) == errSecSuccess, let st = stat else { return nil }
  var info: CFDictionary?
  guard SecCodeCopySigningInformation(st, SecCSFlags(rawValue: kSecCSSigningInformation), &info) == errSecSuccess,
        let d = info as? [String: Any], let certs = d[kSecCodeInfoCertificates as String] as? [SecCertificate],
        let leaf = certs.first else { return nil }
  let data = SecCertificateCopyData(leaf) as Data
  var digest = [UInt8](repeating: 0, count: 20)
  data.withUnsafeBytes { _ = CC_SHA1($0.baseAddress!, CC_LONG(data.count), &digest) }
  return digest.map { String(format: "%02X", $0) }.joined()
}

/// Ist [pid] Belvin mit unserem Zertifikat?
func isJunels(_ pid: pid_t) -> Bool {
  guard pid > 0, let hash = ownLeafHash() else { return false }
  var guest: SecCode?
  let attrs = [kSecGuestAttributePid as String: NSNumber(value: pid)] as CFDictionary
  guard SecCodeCopyGuestWithAttributes(nil, attrs, [], &guest) == errSecSuccess, let g = guest else { return false }
  var req: SecRequirement?
  guard SecRequirementCreateWithString("identifier \"io.t24.offlineAgent\" and certificate leaf = H\"\(hash)\"" as CFString, [], &req) == errSecSuccess,
        let r = req else { return false }
  return SecCodeCheckValidity(g, [], r) == errSecSuccess
}

let app = NSApplication.shared
app.setActivationPolicy(.accessory)

let work = DispatchQueue(label: "junels.helper")
var lastCommand = Date()
var keepListener: NWListener?
var abortedUntil = Date.distantPast

// ------------------------------------------------------------------ Hinweis-Leiste „Belvin steuert“

final class Banner {
  static let shared = Banner()
  private var panel: NSPanel?
  private var hideTimer: Timer?
  private var label: NSTextField?

  func show(_ text: String = "Belvin arbeitet hier – Esc bricht ab", seconds: Double = 12) {
    DispatchQueue.main.async {
      if self.panel == nil {
        let w: CGFloat = 360, h: CGFloat = 34
        let screen = NSScreen.main?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1200, height: 800)
        let p = NSPanel(contentRect: NSRect(x: screen.midX - w / 2, y: screen.maxY - h - 8, width: w, height: h),
                        styleMask: [.nonactivatingPanel, .borderless], backing: .buffered, defer: false)
        p.level = .statusBar
        p.isOpaque = false
        p.backgroundColor = .clear
        p.ignoresMouseEvents = true
        p.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        let v = NSVisualEffectView(frame: NSRect(x: 0, y: 0, width: w, height: h))
        v.material = .hudWindow
        v.appearance = NSAppearance(named: .darkAqua) // weiße Schrift bleibt auch im hellen Modus lesbar
        v.state = .active
        v.wantsLayer = true
        v.layer?.cornerRadius = 17
        let label = NSTextField(labelWithString: text)
        label.font = .systemFont(ofSize: 13, weight: .medium)
        label.textColor = .white
        label.alignment = .center
        label.frame = NSRect(x: 0, y: 8, width: w, height: 18)
        v.addSubview(label)
        p.contentView = v
        self.panel = p
        self.label = label
      }
      self.label?.stringValue = text
      self.panel?.orderFrontRegardless()
      self.hideTimer?.invalidate()
      self.hideTimer = Timer.scheduledTimer(withTimeInterval: seconds, repeats: false) { _ in self.hide() }
    }
  }

  func hide() {
    DispatchQueue.main.async {
      self.hideTimer?.invalidate()
      self.panel?.orderOut(nil)
    }
  }
}

// Eigene Tasten- und Mausereignisse tragen eine Markierung – alles andere kommt von dir.
let ownMark: Int64 = 0x42454C56
var userKeyAt = Date.distantPast

func post(_ e: CGEvent?) {
  e?.setIntegerValueField(.eventSourceUserData, value: ownMark)
  e?.post(tap: .cghidEventTap)
}

// Esc: sofort abbrechen; andere Tasten: du tippst (globaler Tastatur-Monitor braucht die Bedienungshilfen-Freigabe)
NSEvent.addGlobalMonitorForEvents(matching: .keyDown) { e in
  if e.cgEvent?.getIntegerValueField(.eventSourceUserData) == ownMark { return }
  if e.keyCode == 53 {
    if Date().timeIntervalSince(lastCommand) < 20 || Float.shared.working {
      abortedUntil = Date().addingTimeInterval(15)
      Banner.shared.hide()
      Float.shared.stop()
    }
    Badges.shared.hide()
    return
  }
  userKeyAt = Date()
}

func fail(_ text: String) -> NSError { NSError(domain: "junels", code: 20, userInfo: [NSLocalizedDescriptionKey: text]) }

/// Zuletzt benutzte App außer Belvin – für „Zeig Nummern“, wenn du in Belvin getippt hast.
var lastFront: NSRunningApplication?
func isOwn(_ a: NSRunningApplication) -> Bool {
  a.processIdentifier == ProcessInfo.processInfo.processIdentifier || a.processIdentifier == parentPid || (a.bundleIdentifier ?? "").hasPrefix("io.t24.offlineAgent")
}
NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.didActivateApplicationNotification, object: nil, queue: .main) { n in
  if let a = n.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication, !isOwn(a), a.activationPolicy == .regular { lastFront = a }
  Float.shared.arrange()
}

// ------------------------------------------------------------------ Eigener Zeiger und Nummern (nur Anzeige, nehmen keine Klicks an)

func overlayPanel(_ frame: NSRect, _ view: NSView) -> NSPanel {
  let p = NSPanel(contentRect: frame, styleMask: [.nonactivatingPanel, .borderless], backing: .buffered, defer: false)
  p.level = .statusBar
  p.isOpaque = false
  p.backgroundColor = .clear
  p.hasShadow = false
  p.ignoresMouseEvents = true
  p.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
  p.contentView = view
  return p
}

/// Bedienungshilfen zählen von oben links, Fenster von unten links.
func flip(_ r: CGRect) -> NSRect {
  let h = NSScreen.screens.first?.frame.height ?? 0
  return NSRect(x: r.minX, y: h - r.maxY, width: r.width, height: r.height)
}

final class ArrowView: NSView {
  override func draw(_ dirty: NSRect) {
    let h = bounds.height
    let a = NSBezierPath()
    a.move(to: NSPoint(x: 3, y: h - 3))
    a.line(to: NSPoint(x: 3, y: h - 25))
    a.line(to: NSPoint(x: 9, y: h - 19.5))
    a.line(to: NSPoint(x: 13, y: h - 28))
    a.line(to: NSPoint(x: 17.5, y: h - 26))
    a.line(to: NSPoint(x: 13.5, y: h - 17.5))
    a.line(to: NSPoint(x: 21, y: h - 17))
    a.close()
    a.lineJoinStyle = .round
    NSColor(red: 0.56, green: 0.86, blue: 0.75, alpha: 1).setFill()
    a.fill()
    NSColor(red: 0.09, green: 0.15, blue: 0.13, alpha: 1).setStroke()
    a.lineWidth = 2
    a.stroke()
  }
}

final class Pointer {
  static let shared = Pointer()
  private var panel: NSPanel?
  private var timer: Timer?

  func show(_ at: CGPoint, seconds: Double = 4) {
    DispatchQueue.main.async {
      let f = flip(CGRect(x: at.x - 3, y: at.y - 3, width: 30, height: 32))
      if self.panel == nil { self.panel = overlayPanel(f, ArrowView(frame: NSRect(x: 0, y: 0, width: 30, height: 32))) }
      guard let p = self.panel else { return }
      if p.isVisible {
        NSAnimationContext.runAnimationGroup { c in
          c.duration = 0.18
          p.animator().setFrame(f, display: true)
        }
      } else {
        p.setFrame(f, display: true)
        p.orderFrontRegardless()
      }
      self.timer?.invalidate()
      self.timer = Timer.scheduledTimer(withTimeInterval: seconds, repeats: false) { _ in self.hide() }
    }
    usleep(200_000)
  }

  func hide() {
    DispatchQueue.main.async {
      self.timer?.invalidate()
      self.panel?.orderOut(nil)
    }
  }
}

final class BadgeView: NSView {
  var items: [(Int, NSRect)] = []
  override func draw(_ dirty: NSRect) {
    let font = NSFont.systemFont(ofSize: 12, weight: .bold)
    for (n, r) in items {
      let pill = NSBezierPath(roundedRect: r, xRadius: r.height / 2, yRadius: r.height / 2)
      NSColor(red: 0.94, green: 0.83, blue: 0.56, alpha: 1).setFill()
      pill.fill()
      NSColor(red: 0.13, green: 0.16, blue: 0.19, alpha: 1).setStroke()
      pill.lineWidth = 1
      pill.stroke()
      let t = NSAttributedString(string: "\(n)", attributes: [.font: font, .foregroundColor: NSColor(red: 0.13, green: 0.16, blue: 0.19, alpha: 1)])
      let s = t.size()
      t.draw(at: NSPoint(x: r.midX - s.width / 2, y: r.midY - s.height / 2))
    }
  }
}

final class Badges {
  static let shared = Badges()
  private var panel: NSPanel?
  private var timer: Timer?

  /// [items]: Nummer und Lage in Bedienungshilfen-Koordinaten
  func show(_ items: [(Int, CGRect)], over window: CGRect, seconds: Double) {
    DispatchQueue.main.async {
      self.panel?.orderOut(nil)
      let f = flip(window)
      let v = BadgeView(frame: NSRect(origin: .zero, size: f.size))
      v.items = items.map { (n, r) in
        let b = flip(r)
        return (n, NSRect(x: b.minX - f.minX, y: b.minY - f.minY, width: b.width, height: b.height))
      }
      let p = overlayPanel(f, v)
      p.orderFrontRegardless()
      self.panel = p
      self.timer?.invalidate()
      self.timer = Timer.scheduledTimer(withTimeInterval: seconds, repeats: false) { _ in self.hide() }
    }
  }

  func hide() {
    DispatchQueue.main.async {
      self.timer?.invalidate()
      self.panel?.orderOut(nil)
      self.panel = nil
      work.async { badges = [:] }
    }
  }
}

// ------------------------------------------------------------------ Bedienelemente lesen (Accessibility)

struct Element {
  let ax: AXUIElement
  let role: String
  let label: String
  let frame: CGRect
  let secure: Bool
}

var elements: [Int: Element] = [:]
var elementsPid: pid_t = 0
var elementsWindow: AXUIElement?

/// Nummern auf dem Bildschirm („Klick 2“); behalten ihre Nummer, solange es den Knopf gibt
var badges: [Int: Element] = [:]
var lastBadges: [Int: String] = [:]
var badgesPid: pid_t = 0
var badgesWindow: AXUIElement?

func attr(_ e: AXUIElement, _ name: String) -> AnyObject? {
  var v: AnyObject?
  return AXUIElementCopyAttributeValue(e, name as CFString, &v) == .success ? v : nil
}

func str(_ e: AXUIElement, _ name: String) -> String {
  if let s = attr(e, name) as? String { return s.trimmingCharacters(in: .whitespacesAndNewlines) }
  if let n = attr(e, name) as? NSNumber { return n.stringValue }
  return ""
}

func frame(_ e: AXUIElement) -> CGRect {
  var p = CGPoint.zero, s = CGSize.zero
  if let v = attr(e, kAXPositionAttribute) { AXValueGetValue(v as! AXValue, .cgPoint, &p) }
  if let v = attr(e, kAXSizeAttribute) { AXValueGetValue(v as! AXValue, .cgSize, &s) }
  return CGRect(origin: p, size: s)
}

let roleNames: [String: String] = [
  "AXButton": "Knopf", "AXTextField": "Textfeld", "AXTextArea": "Textfeld", "AXSearchField": "Suchfeld",
  "AXCheckBox": "Häkchen", "AXRadioButton": "Option", "AXPopUpButton": "Auswahl", "AXComboBox": "Auswahl",
  "AXMenuButton": "Menü", "AXMenuItem": "Menüpunkt", "AXLink": "Link", "AXTab": "Reiter", "AXRadioGroup": "Reiter",
  "AXSlider": "Regler", "AXIncrementor": "Zähler", "AXDisclosureTriangle": "Aufklappen", "AXCell": "Zeile",
  "AXRow": "Zeile", "AXStaticText": "Text", "AXHeading": "Überschrift", "AXImage": "Bild",
]
let interactive: Set<String> = [
  "AXButton", "AXTextField", "AXTextArea", "AXSearchField", "AXCheckBox", "AXRadioButton", "AXPopUpButton",
  "AXComboBox", "AXMenuButton", "AXMenuItem", "AXLink", "AXTab", "AXSlider", "AXIncrementor", "AXDisclosureTriangle", "AXRow", "AXCell",
]

func focusedWindow(_ pid: pid_t) -> AXUIElement? {
  let axApp = AXUIElementCreateApplication(pid)
  AXUIElementSetMessagingTimeout(axApp, 2.5)
  if let w = attr(axApp, kAXFocusedWindowAttribute) { return (w as! AXUIElement) }
  return (attr(axApp, kAXWindowsAttribute) as? [AXUIElement])?.first
}

let valued: Set<String> = ["AXStaticText", "AXTextField", "AXTextArea", "AXSearchField", "AXComboBox", "AXCheckBox", "AXRadioButton", "AXSlider", "AXPopUpButton"]

/// Beschriftung eines Elements – beim Lesen und bei der Prüfung vor dem Klick auf dieselbe Weise.
func labelOf(_ e: AXUIElement, _ role: String) -> String {
  var label = str(e, kAXTitleAttribute)
  if label.isEmpty { label = str(e, kAXDescriptionAttribute) }
  if role == "AXStaticText" {
    let v = str(e, kAXValueAttribute)
    if !v.isEmpty { label = v }
  }
  return label.isEmpty ? str(e, "AXPlaceholderValue") : label
}

/// Alle sichtbaren Elemente des Fensters, in Lesereihenfolge.
func walkWindow(_ window: AXUIElement, limit: Int = 2500, _ visit: (AXUIElement, String, CGRect) -> Bool) {
  var visited = 0
  func walk(_ e: AXUIElement, _ depth: Int) -> Bool {
    if visited > limit || depth > 30 { return false }
    visited += 1
    let role = str(e, kAXRoleAttribute)
    let f = frame(e)
    if f.width > 1 && f.height > 1, !visit(e, role, f) { return false }
    if let kids = attr(e, kAXChildrenAttribute) as? [AXUIElement] {
      for k in kids where !walk(k, depth + 1) { return false }
    }
    return true
  }
  _ = walk(window, 0)
}

func readWindow(pid: pid_t, maxItems: Int = 140) -> (String, String) {
  guard let window = focusedWindow(pid) else {
    elements = [:]
    return ("", "")
  }
  let title = str(window, kAXTitleAttribute)
  elements = [:]
  elementsPid = pid
  elementsWindow = window
  var lines: [String] = []
  var n = 0
  var seenText = Set<String>()
  walkWindow(window) { e, role, f in
    let isInteractive = interactive.contains(role)
    let isText = role == "AXStaticText" || role == "AXHeading"
    if !isInteractive && !isText { return true }
    let label = labelOf(e, role)
    if isText {
      let t = String(label.prefix(160))
      if !t.isEmpty && seenText.insert(t).inserted { lines.append("  · \(t)") }
      return true
    }
    let secure = str(e, kAXSubroleAttribute) == "AXSecureTextField"
    let value = valued.contains(role) ? str(e, kAXValueAttribute) : ""
    if (role == "AXRow" || role == "AXCell") && label.isEmpty && value.isEmpty { return true }
    let placeholder = str(e, "AXPlaceholderValue")
    let enabled = (attr(e, kAXEnabledAttribute) as? Bool) ?? true
    n += 1
    elements[n] = Element(ax: e, role: role, label: label, frame: f, secure: secure)
    var d = "[\(n)] \(secure ? "Passwortfeld (gesperrt)" : (roleNames[role] ?? role))"
    if !label.isEmpty { d += label == placeholder ? " (Hinweis: \(String(label.prefix(60))))" : " „\(String(label.prefix(80)))“" }
    if !value.isEmpty && !secure && value != label { d += " = „\(String(value.prefix(120)))“" }
    if !enabled { d += " (inaktiv)" }
    lines.append(d)
    return n < maxItems
  }
  if n >= maxItems { lines.append("… (weitere Elemente gekürzt – scrollen oder genauer lesen)") }
  return (title, lines.joined(separator: "\n"))
}

// ------------------------------------------------------------------ Ziel prüfen

/// Das Element, wie es JETZT ist: gleiches Fenster, gleicher Knopf. Wurde die Ansicht neu aufgebaut, wird es über Art und
/// Beschriftung wiedergefunden – aber nur, wenn es eindeutig ist. Sonst wird nichts angeklickt.
func locate(_ el: Element) throws -> (AXUIElement, CGRect) {
  let changed = "Das Ziel hat sich seit dem Lesen geändert – nichts geklickt. Lies das Fenster neu und entscheide dann."
  guard let old = elementsWindow, let now = focusedWindow(elementsPid), CFEqual(old, now) else {
    throw fail("Es ist jetzt ein anderes Fenster offen als beim Lesen – nichts geklickt. Lies neu und entscheide dann.")
  }
  let role = str(el.ax, kAXRoleAttribute)
  let f = frame(el.ax)
  if role == el.role && f.width > 1 && f.height > 1 && labelOf(el.ax, role) == el.label {
    // Ohne Beschriftung hilft nur die Lage: Hat es sich bewegt, ist unklar, ob es noch dasselbe ist
    if el.label.isEmpty && (abs(f.midX - el.frame.midX) > 6 || abs(f.midY - el.frame.midY) > 6) { throw fail(changed) }
    return (el.ax, f)
  }
  if el.label.isEmpty { throw fail(changed) }
  var hits: [(AXUIElement, CGRect)] = []
  walkWindow(now) { e, r, fr in
    if r == el.role && labelOf(e, r) == el.label { hits.append((e, fr)) }
    return hits.count < 2
  }
  guard hits.count == 1 else { throw fail(changed) }
  return hits[0]
}

/// Liegt an dieser Stelle wirklich ein Fenster der App – oder etwas anderes darüber?
func checkUncovered(_ p: CGPoint, _ pid: pid_t) throws {
  guard let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]] else { return }
  let me = ProcessInfo.processInfo.processIdentifier
  for w in list {
    guard let owner = w[kCGWindowOwnerPID as String] as? Int32, owner != me,
          let b = w[kCGWindowBounds as String] as? NSDictionary, let r = CGRect(dictionaryRepresentation: b), r.contains(p) else { continue }
    if owner == pid { return }
    if (w[kCGWindowAlpha as String] as? Double ?? 1) < 0.05 { continue }
    // Menüleiste, Dock und Einblendungen liegen immer oben – nur gewöhnliche Fenster verdecken
    if (w[kCGWindowLayer as String] as? Int ?? 0) != 0 { continue }
    throw fail("Ein Fenster von „\(w[kCGWindowOwnerName as String] as? String ?? "einer anderen App")“ liegt darüber – nichts geklickt.")
  }
  throw fail("An dieser Stelle ist kein Fenster der App – nichts geklickt.")
}

// ------------------------------------------------------------------ Hat es gewirkt?

/// Zustand des Fensters in Kurzform: Elemente, Werte, Fokus, offene Fenster.
func signature(_ pid: pid_t) -> [String] {
  let axApp = AXUIElementCreateApplication(pid)
  AXUIElementSetMessagingTimeout(axApp, 1.5)
  var out: [String] = ["fenster \((attr(axApp, kAXWindowsAttribute) as? [AXUIElement])?.count ?? 0)"]
  guard let w = focusedWindow(pid) else { return out }
  out.append("titel \(str(w, kAXTitleAttribute))")
  walkWindow(w, limit: 600) { e, role, f in
    if interactive.contains(role) || role == "AXStaticText" || role == "AXHeading" || role == "AXMenu" || role == "AXSheet" {
      let v = valued.contains(role) ? str(e, kAXValueAttribute) : ""
      let on = (attr(e, kAXEnabledAttribute) as? Bool) ?? true
      let sel = (attr(e, kAXSelectedAttribute) as? Bool) ?? false
      out.append("\(role)|\(labelOf(e, role))|\(v)|\(on)|\(sel)|\(Int(f.minX)),\(Int(f.minY))")
    }
    return true
  }
  return out
}

struct Before {
  let pid: pid_t
  let state: [String]
  let picture: [UInt8]?
}

func before(_ pid: pid_t) -> Before { Before(pid: pid, state: signature(pid), picture: smallPicture(pid)) }

/// „ja“: Fenster hat sich geändert · „nein“: weder Elemente noch Bild · „unklar“: Elemente gleich, Bild nicht prüfbar
func outcome(_ b: Before) -> String {
  for wait in [150_000, 200_000, 350_000, 600_000] as [useconds_t] {
    usleep(wait)
    if signature(b.pid) != b.state { return "ja" }
  }
  guard let old = b.picture, let new = smallPicture(b.pid) else { return "unklar" }
  return differs(old, new) > 0.0015 ? "ja" : "nein"
}

/// Anteil deutlich veränderter Punkte (ein blinkender Cursor bleibt darunter). Je Punkt vier Bytes: Rot, Grün, Blau, frei.
func differs(_ a: [UInt8], _ b: [UInt8]) -> Double {
  if a.count != b.count || a.isEmpty { return 1 }
  var n = 0
  for i in stride(from: 0, to: a.count, by: 4) where (0..<3).contains(where: { abs(Int(a[i + $0]) - Int(b[i + $0])) > 24 }) { n += 1 }
  return Double(n) / Double(a.count / 4)
}

func pixels(_ img: CGImage, width: Int) -> [UInt8] {
  let h = max(1, img.height * width / max(1, img.width))
  var px = [UInt8](repeating: 0, count: width * h * 4)
  px.withUnsafeMutableBytes { raw in
    guard let ctx = CGContext(data: raw.baseAddress, width: width, height: h, bitsPerComponent: 8, bytesPerRow: width * 4,
                              space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else { return }
    ctx.interpolationQuality = .medium
    ctx.draw(img, in: CGRect(x: 0, y: 0, width: width, height: h))
  }
  return px
}

func smallPicture(_ pid: pid_t) -> [UInt8]? {
  guard CGPreflightScreenCaptureAccess(), let (img, _) = try? capture(pid: pid, maxSide: 900) else { return nil }
  return pixels(img, width: 500)
}

// ------------------------------------------------------------------ Maus & Tastatur

func center(_ r: CGRect) -> CGPoint { CGPoint(x: r.midX, y: r.midY) }

/// Deine Maus kurz ausleihen und danach zurückstellen. Hältst du gerade eine Taste gedrückt, wird bis zu 5 Sekunden gewartet.
func borrowMouse(_ p: CGPoint, _ pid: pid_t, _ body: () -> Void) throws {
  // Kommt die App nach vorne, während du tippst, landen deine Buchstaben dort
  try waitForQuietKeys()
  try bringToFront(pid)
  try checkUncovered(p, pid)
  var waited = 0
  while CGEventSource.buttonState(.hidSystemState, button: .left) {
    usleep(100_000)
    waited += 1
    if waited > 50 { throw fail("Du hältst gerade die Maustaste – ich habe nicht geklickt.") }
  }
  let home = CGEvent(source: nil)?.location
  body()
  usleep(80_000)
  if let h = home {
    CGWarpMouseCursorPosition(h)
    CGAssociateMouseAndMouseCursorPosition(1)
  }
}

func mouseClick(_ p: CGPoint, double: Bool = false) {
  let src = CGEventSource(stateID: .hidSystemState)
  post(CGEvent(mouseEventSource: src, mouseType: .mouseMoved, mouseCursorPosition: p, mouseButton: .left))
  usleep(40_000)
  for i in 1...(double ? 2 : 1) {
    let d = CGEvent(mouseEventSource: src, mouseType: .leftMouseDown, mouseCursorPosition: p, mouseButton: .left)
    let u = CGEvent(mouseEventSource: src, mouseType: .leftMouseUp, mouseCursorPosition: p, mouseButton: .left)
    d?.setIntegerValueField(.mouseEventClickState, value: Int64(i))
    u?.setIntegerValueField(.mouseEventClickState, value: Int64(i))
    post(d)
    usleep(30_000)
    post(u)
    usleep(60_000)
  }
}

/// Wartet, bis du eine Weile nicht getippt hast – sonst landen deine und Belvins Buchstaben durcheinander.
func waitForQuietKeys() throws {
  var waited = 0
  while Date().timeIntervalSince(userKeyAt) < 1.5 {
    usleep(100_000)
    waited += 1
    if waited > 80 { throw fail("Du tippst gerade – Belvin hat pausiert und nichts eingegeben. Danach kann es weitergehen.") }
  }
}

func frontPid() -> pid_t { NSWorkspace.shared.frontmostApplication?.processIdentifier ?? 0 }

func typeText(_ text: String, into pid: pid_t) throws {
  let start = Date()
  let src = CGEventSource(stateID: .hidSystemState)
  let units = Array(text.utf16)
  var i = 0
  while i < units.count {
    if userKeyAt > start { throw fail("Du hast selbst getippt – Belvin hat nach \(i) von \(units.count) Zeichen aufgehört. Lies das Feld neu.") }
    if Date() < abortedUntil { throw fail("Vom Nutzer mit Esc abgebrochen – Belvin hört auf.") }
    if frontPid() != pid { throw fail("Eine andere App hat jetzt die Tastatur – Belvin hat nach \(i) von \(units.count) Zeichen aufgehört.") }
    var end = min(i + 16, units.count)
    // Emoji nicht in der Mitte teilen
    if end < units.count, UTF16.isLeadSurrogate(units[end - 1]) { end -= 1 }
    let chunk = Array(units[i..<end])
    let down = CGEvent(keyboardEventSource: src, virtualKey: 0, keyDown: true)
    let up = CGEvent(keyboardEventSource: src, virtualKey: 0, keyDown: false)
    chunk.withUnsafeBufferPointer { b in
      down?.keyboardSetUnicodeString(stringLength: chunk.count, unicodeString: b.baseAddress)
      up?.keyboardSetUnicodeString(stringLength: chunk.count, unicodeString: b.baseAddress)
    }
    // Eine eben gedrückte cmd-Taste darf nicht in den Text hineinwirken
    down?.flags = []
    up?.flags = []
    post(down)
    post(up)
    usleep(25_000)
    i = end
  }
}

/// Tastencode für ein Zeichen im aktuellen Tastaturlayout (QWERTZ/QWERTY egal).
func keyCode(for ch: Character) -> CGKeyCode? {
  guard let src = TISCopyCurrentKeyboardLayoutInputSource()?.takeRetainedValue(),
        let ptr = TISGetInputSourceProperty(src, kTISPropertyUnicodeKeyLayoutData) else { return nil }
  let data = Unmanaged<CFData>.fromOpaque(ptr).takeUnretainedValue() as Data
  let target = String(ch).lowercased()
  return data.withUnsafeBytes { raw -> CGKeyCode? in
    guard let layout = raw.baseAddress?.assumingMemoryBound(to: UCKeyboardLayout.self) else { return nil }
    for code in 0..<128 {
      var dead: UInt32 = 0
      var len = 0
      var chars = [UniChar](repeating: 0, count: 4)
      let r = UCKeyTranslate(layout, UInt16(code), UInt16(kUCKeyActionDown), 0, UInt32(LMGetKbdType()),
                             OptionBits(1 << kUCKeyTranslateNoDeadKeysBit), &dead, 4, &len, &chars)
      if r == noErr, len > 0, String(utf16CodeUnits: chars, count: len).lowercased() == target { return CGKeyCode(code) }
    }
    return nil
  }
}

let namedKeys: [String: CGKeyCode] = [
  "return": 36, "enter": 36, "eingabe": 36, "tab": 48, "space": 49, "leertaste": 49, "delete": 51, "backspace": 51,
  "loeschen": 51, "escape": 53, "esc": 53, "links": 123, "left": 123, "rechts": 124, "right": 124, "runter": 125,
  "down": 125, "hoch": 126, "up": 126, "pageup": 116, "pagedown": 121, "bildhoch": 116, "bildrunter": 121, "home": 115, "end": 119,
  "f1": 122, "f2": 120, "f3": 99, "f4": 118, "f5": 96,
]

func pressKeys(_ combo: String) throws {
  var flags: CGEventFlags = []
  var key: CGKeyCode?
  for raw in combo.lowercased().replacingOccurrences(of: " ", with: "").split(separator: "+") {
    let p = String(raw)
    switch p {
    case "cmd", "command", "befehl", "⌘": flags.insert(.maskCommand)
    case "shift", "umschalt", "⇧": flags.insert(.maskShift)
    case "alt", "option", "⌥", "wahl": flags.insert(.maskAlternate)
    case "ctrl", "control", "strg", "^": flags.insert(.maskControl)
    default:
      if let k = namedKeys[p] { key = k } else if p.count == 1, let k = keyCode(for: p.first!) { key = k }
    }
  }
  guard let k = key else { throw NSError(domain: "junels", code: 3, userInfo: [NSLocalizedDescriptionKey: "Unbekannte Taste: \(combo)"]) }
  if flags.contains(.maskCommand) && (k == 12 || keyCodeIs(k, "q")) {
    throw NSError(domain: "junels", code: 4, userInfo: [NSLocalizedDescriptionKey: "Programme beenden (⌘Q) macht Belvin nicht"])
  }
  let src = CGEventSource(stateID: .hidSystemState)
  let d = CGEvent(keyboardEventSource: src, virtualKey: k, keyDown: true)
  let u = CGEvent(keyboardEventSource: src, virtualKey: k, keyDown: false)
  d?.flags = flags
  u?.flags = flags
  post(d)
  usleep(30_000)
  post(u)
}

func keyCodeIs(_ k: CGKeyCode, _ ch: Character) -> Bool { keyCode(for: ch) == k }

func scroll(at p: CGPoint, down: Bool, amount: Int32) {
  let src = CGEventSource(stateID: .hidSystemState)
  post(CGEvent(mouseEventSource: src, mouseType: .mouseMoved, mouseCursorPosition: p, mouseButton: .left))
  usleep(30_000)
  post(CGEvent(scrollWheelEvent2Source: src, units: .line, wheelCount: 1, wheel1: down ? -amount : amount, wheel2: 0, wheel3: 0))
  usleep(60_000)
}

// ------------------------------------------------------------------ Apps

func runningApp(_ id: String) -> NSRunningApplication? {
  let q = id.lowercased()
  let apps = NSWorkspace.shared.runningApplications.filter { $0.activationPolicy == .regular }
  return apps.first { $0.bundleIdentifier?.lowercased() == q }
    ?? apps.first { ($0.localizedName ?? "").lowercased() == q }
}

/// App, die vor Belvins erster Aktion vorne war – nach „fertig“ kommt sie zurück.
var frontBefore: NSRunningApplication?

func activate(_ a: NSRunningApplication) {
  if let f = NSWorkspace.shared.frontmostApplication, f.processIdentifier != a.processIdentifier, frontBefore == nil { frontBefore = f }
  if #available(macOS 14.0, *) { a.activate() } else { a.activate(options: [.activateIgnoringOtherApps]) }
  usleep(250_000)
}

/// App nach vorne holen und sicherstellen, dass sie dort ist (für Maus und Tastatur nötig).
func bringToFront(_ pid: pid_t) throws {
  if frontPid() == pid { return }
  guard let a = NSRunningApplication(processIdentifier: pid) else { throw fail("Die App läuft nicht mehr.") }
  activate(a)
  for _ in 0..<12 {
    if frontPid() == pid { return }
    usleep(100_000)
  }
  // Manche Programme folgen nur der Bedienungshilfe
  AXUIElementSetAttributeValue(AXUIElementCreateApplication(pid), kAXFrontmostAttribute as CFString, kCFBooleanTrue)
  usleep(300_000)
  if frontPid() != pid { throw fail("Die App kam nicht in den Vordergrund – nichts eingegeben.") }
}

// ------------------------------------------------------------------ Bildschirmfoto (nur das Fenster der App)

/// Größtes sichtbares Fenster der App als Bild, längste Seite höchstens [maxSide]; dazu seine Lage am Bildschirm.
func capture(pid: pid_t, maxSide: CGFloat) throws -> (CGImage, CGRect) {
  guard #available(macOS 14.0, *) else { throw fail("Bildschirmfoto braucht macOS 14 oder neuer") }
  let sem = DispatchSemaphore(value: 0)
  var result: Result<(CGImage, CGRect), Error> = .failure(fail("Zeitüberschreitung beim Bildschirmfoto"))
  Task {
    do {
      let content = try await SCShareableContent.excludingDesktopWindows(true, onScreenWindowsOnly: true)
      let wins = content.windows.filter { $0.owningApplication?.processID == pid && $0.frame.width > 80 && $0.frame.height > 80 }
      guard let w = wins.max(by: { $0.frame.width * $0.frame.height < $1.frame.width * $1.frame.height }) else {
        throw fail("Kein sichtbares Fenster der App")
      }
      let cfg = SCStreamConfiguration()
      let filter = SCContentFilter(desktopIndependentWindow: w)
      // Nie größer als der Bildschirm wirklich zeigt, sonst füllt das Fenster nur einen Teil des Bilds
      let scale = min(CGFloat(filter.pointPixelScale), maxSide / max(w.frame.width, w.frame.height))
      cfg.width = max(1, Int(w.frame.width * scale))
      cfg.height = max(1, Int(w.frame.height * scale))
      cfg.showsCursor = false
      cfg.scalesToFit = true
      let img = try await SCScreenshotManager.captureImage(contentFilter: filter, configuration: cfg)
      result = .success((img, w.frame))
    } catch {
      result = .failure(error)
    }
    sem.signal()
  }
  _ = sem.wait(timeout: .now() + 10)
  return try result.get()
}

func savePng(_ img: CGImage, _ path: String) throws {
  guard let png = NSBitmapImageRep(cgImage: img).representation(using: .png, properties: [:]) else { throw fail("Bild ließ sich nicht speichern") }
  try png.write(to: URL(fileURLWithPath: path))
}

/// Ausschnitt um eine Stelle (0–1000 über das Fenster) in Punkten, am Rand verschoben statt abgeschnitten.
func cutout(_ x: Double, _ y: Double, _ win: CGRect, _ w: CGFloat, _ h: CGFloat) -> CGRect {
  let cw = min(w, win.width), ch = min(h, win.height)
  let cx = win.width * CGFloat(x) / 1000, cy = win.height * CGFloat(y) / 1000
  return CGRect(x: min(max(0, cx - cw / 2), win.width - cw), y: min(max(0, cy - ch / 2), win.height - ch), width: cw, height: ch)
}

func crop(_ img: CGImage, _ r: CGRect, _ win: CGRect) -> CGImage? {
  let s = CGFloat(img.width) / win.width
  return img.cropping(to: CGRect(x: r.minX * s, y: r.minY * s, width: r.width * s, height: r.height * s))
}

/// Am Bild gefundene Stelle, bevor du zustimmst: Lage des Fensters und Aussehen rundherum. Geklickt wird nur, wenn beides noch stimmt.
var marked: (pid: pid_t, window: CGRect, x: Double, y: Double, look: [UInt8])?

func lookAt(_ pid: pid_t, _ x: Double, _ y: Double) throws -> (CGRect, [UInt8]) {
  let (img, win) = try capture(pid: pid, maxSide: 2400)
  guard let c = crop(img, cutout(x, y, win, 200, 90), win) else { throw fail("Stelle liegt außerhalb des Fensters") }
  return (win, pixels(c, width: 200))
}

// ------------------------------------------------------------------ Befehle

/// Knopf drücken: wenn möglich direkt (ohne Maus, auch im Hintergrund), sonst mit kurz ausgeliehener Maus.
func click(_ el: Element, double: Bool) throws -> [String: Any] {
  let (ax, f) = try locate(el)
  if (attr(ax, kAXEnabledAttribute) as? Bool) == false { throw fail("„\(el.label)“ ist gerade inaktiv und lässt sich nicht anklicken.") }
  let was = before(elementsPid)
  let p = center(f)
  Pointer.shared.show(p)
  var names: CFArray?
  AXUIElementCopyActionNames(ax, &names)
  var how = "direkt"
  if !double, ((names as? [String]) ?? []).contains(kAXPressAction) {
    let r = AXUIElementPerformAction(ax, kAXPressAction as CFString)
    // „cannotComplete“: Der Klick kam an, die App ist nur beschäftigt (z. B. offenes Menü). Dann nicht zusätzlich mit der Maus klicken.
    if r != .success && r != .cannotComplete {
      how = "maus"
      try borrowMouse(p, elementsPid) { mouseClick(p) }
    }
  } else {
    how = "maus"
    try borrowMouse(p, elementsPid) { mouseClick(p, double: double) }
  }
  return ["ok": true, "label": el.label, "role": el.role, "how": how, "effect": outcome(was)]
}

func type(_ el: Element, _ text: String, replace: Bool) throws -> [String: Any] {
  if el.secure { throw fail("Passwortfelder füllt Belvin nie aus – das machst du selbst.") }
  try waitForQuietKeys()
  let (ax, f) = try locate(el)
  let pid = elementsPid
  try bringToFront(pid)
  Pointer.shared.show(center(f))
  let axApp = AXUIElementCreateApplication(pid)
  func hasFocus() -> Bool {
    guard let raw = attr(axApp, kAXFocusedUIElementAttribute) else { return false }
    let e = raw as! AXUIElement
    if CFEqual(e, ax) { return true }
    // Suchfelder und Webseiten melden manchmal ein inneres Feld
    let r = str(e, kAXRoleAttribute)
    return (r == "AXTextField" || r == "AXTextArea" || r == "AXComboBox" || r == "AXSearchField") && f.insetBy(dx: -4, dy: -4).contains(center(frame(e)))
  }
  AXUIElementSetAttributeValue(ax, kAXFocusedAttribute as CFString, kCFBooleanTrue)
  usleep(150_000)
  if !hasFocus() {
    try borrowMouse(center(f), pid) { mouseClick(center(f)) }
    usleep(150_000)
    if !hasFocus() { throw fail("Das Feld hat die Tastatur nicht bekommen – nichts getippt.") }
  }
  let was = before(pid)
  if replace && !str(ax, kAXValueAttribute).isEmpty {
    // Alles markieren: direkt, sonst mit der Tastatur
    var all = CFRange(location: 0, length: str(ax, kAXValueAttribute).utf16.count)
    let range = AXValueCreate(.cfRange, &all)
    if range == nil || AXUIElementSetAttributeValue(ax, kAXSelectedTextRangeAttribute as CFString, range!) != .success { try pressKeys("cmd+a") }
    usleep(120_000)
  }
  try typeText(text, into: pid)
  usleep(200_000)
  let value = str(ax, kAXValueAttribute)
  let flat = { (s: String) in s.components(separatedBy: .whitespacesAndNewlines).filter { !$0.isEmpty }.joined(separator: " ") }
  if flat(value).contains(flat(text)) { return ["ok": true, "label": el.label, "effect": "ja"] }
  return ["ok": true, "label": el.label, "effect": value.isEmpty ? outcome(was) : "anders", "value": String(value.prefix(200))]
}

/// Nummern an die Knöpfe und Felder des Fensters heften. Was es schon gab, behält seine Nummer.
func showNumbers(_ a: NSRunningApplication, seconds: Double) throws -> [String: Any] {
  try bringToFront(a.processIdentifier)
  let mine = (elements, elementsPid, elementsWindow)
  defer { (elements, elementsPid, elementsWindow) = mine }
  _ = readWindow(pid: a.processIdentifier, maxItems: 400)
  guard let w = elementsWindow else { throw fail("Kein Fenster gefunden") }
  let win = frame(w)
  let usable = elements.sorted { $0.key < $1.key }.map { $0.value }.filter {
    !$0.label.isEmpty && !$0.secure && $0.role != "AXRow" && $0.role != "AXCell" && win.insetBy(dx: -1, dy: -1).contains(center($0.frame))
  }
  func key(_ e: Element) -> String { "\(e.role)|\(e.label)" }
  var count: [String: Int] = [:]
  for e in usable { count[key(e), default: 0] += 1 }
  var taken: [CGRect] = []
  var chosen: [(Element, CGRect)] = []
  for e in usable where chosen.count < 60 {
    let r = CGRect(x: max(win.minX, e.frame.minX - 6), y: max(win.minY, e.frame.minY - 7), width: 26, height: 18)
    if taken.contains(where: { $0.intersects(r) }) { continue }
    taken.append(r)
    chosen.append((e, r))
  }
  let kept = Dictionary(lastBadges.map { ($0.value, $0.key) }, uniquingKeysWith: { x, _ in x })
  var used = Set<Int>()
  var out: [Int: (Element, CGRect)] = [:]
  for (e, r) in chosen {
    if count[key(e)] == 1, let n = kept[key(e)], used.insert(n).inserted { out[n] = (e, r) }
  }
  var next = 1
  for (e, r) in chosen where !out.values.contains(where: { CFEqual($0.0.ax, e.ax) }) {
    while used.contains(next) { next += 1 }
    used.insert(next)
    out[next] = (e, r)
  }
  if out.isEmpty { throw fail("In diesem Fenster finde ich keine Knöpfe, die sich nummerieren lassen.") }
  badges = out.mapValues { $0.0 }
  (badgesPid, badgesWindow) = (elementsPid, w)
  lastBadges = out.mapValues { key($0.0) }
  Badges.shared.show(out.map { ($0.key, $0.value.1) }, over: win, seconds: seconds)
  return ["ok": true, "count": out.count, "items": out.sorted { $0.key < $1.key }.map { ["nr": $0.key, "label": $0.value.0.label] as [String: Any] }]
}

func handle(_ req: [String: Any]) -> [String: Any] {
  guard !token.isEmpty, (req["token"] as? String) == token else { return ["ok": false, "error": "Nicht berechtigt"] }
  let cmd = req["cmd"] as? String ?? ""
  if cmd == "ping" { return ["ok": true] }
  if cmd == "quit" {
    DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) { exit(0) }
    return ["ok": true]
  }
  if cmd == "status" {
    let ax = AXIsProcessTrusted()
    let screen = CGPreflightScreenCaptureAccess()
    return ["ok": true, "accessibility": ax, "screen": screen]
  }
  if cmd == "request" {
    let opts = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary
    let ax = AXIsProcessTrustedWithOptions(opts)
    let screen = (req["screen"] as? Bool ?? false) ? CGRequestScreenCaptureAccess() : CGPreflightScreenCaptureAccess()
    return ["ok": true, "accessibility": ax, "screen": screen]
  }
  // Nur mitlesen („Im Blick behalten“): keine Leiste, und die Nummern der laufenden Arbeit bleiben gültig
  let quiet = req["activate"] as? Bool == false && !(req["keep"] as? Bool ?? false)
  // Neue Arbeit: die App, die jetzt vorne ist, kommt am Ende zurück
  if Date().timeIntervalSince(lastCommand) > 90 { frontBefore = nil }
  lastCommand = Date()
  if !quiet && Date() < abortedUntil { return ["ok": false, "error": "Vom Nutzer mit Esc abgebrochen – Belvin hört auf."] }
  if cmd == "done" {
    Banner.shared.hide()
    DispatchQueue.main.async { Float.shared.idle() }
    Pointer.shared.hide()
    // zurück zu dem, was du davor offen hattest – außer du hast inzwischen selbst gewechselt
    if let f = frontBefore, !f.isTerminated, frontPid() == elementsPid { activate(f) }
    frontBefore = nil
    return ["ok": true]
  }
  if cmd == "banner" {
    let t = req["text"] as? String ?? ""
    if Float.shared.on { DispatchQueue.main.async { Float.shared.step(String(t.prefix(90))) } } else if t.isEmpty { Banner.shared.hide() } else { Banner.shared.show(String(t.prefix(60)), seconds: 40) }
    return ["ok": true]
  }
  if cmd == "front" {
    let now = NSWorkspace.shared.frontmostApplication
    let own = now.map { $0.processIdentifier == parentPid } ?? false
    guard let a = now.flatMap({ isOwn($0) ? nil : $0 }) ?? lastFront, !a.isTerminated else { return ["ok": false, "error": "Kein anderes Programm offen"] }
    return ["ok": true, "id": a.bundleIdentifier ?? "", "name": a.localizedName ?? "", "own": own]
  }
  if cmd == "hidenumbers" {
    let had = !badges.isEmpty
    badges = [:]
    Badges.shared.hide()
    return ["ok": true, "had": had]
  }
  guard AXIsProcessTrusted() else {
    return ["ok": false, "error": "Der Belvin Helfer hat noch keine Freigabe für „Bedienungshilfen“ (Systemeinstellungen → Datenschutz & Sicherheit → Bedienungshilfen)."]
  }
  if !quiet && !Float.shared.on { Banner.shared.show() }
  do {
    switch cmd {
    case "apps":
      let list = NSWorkspace.shared.runningApplications.filter { $0.activationPolicy == .regular }.map {
        ["name": $0.localizedName ?? "", "id": $0.bundleIdentifier ?? "", "front": $0.isActive] as [String: Any]
      }
      return ["ok": true, "apps": list]
    case "open":
      let id = req["app"] as? String ?? ""
      if let a = runningApp(id) {
        activate(a)
        return ["ok": true]
      }
      guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: id) else {
        return ["ok": false, "error": "App „\(id)“ nicht gefunden"]
      }
      let sem = DispatchSemaphore(value: 0)
      var err: Error?
      let cfg = NSWorkspace.OpenConfiguration()
      cfg.activates = true
      NSWorkspace.shared.openApplication(at: url, configuration: cfg) { _, e in
        err = e
        sem.signal()
      }
      _ = sem.wait(timeout: .now() + 15)
      if let e = err { throw e }
      usleep(1_200_000)
      return ["ok": true]
    case "read":
      guard let a = runningApp(req["app"] as? String ?? "") else { return ["ok": false, "error": "App läuft nicht – erst öffnen"] }
      let mine = (elements, elementsPid, elementsWindow)
      defer { if quiet { (elements, elementsPid, elementsWindow) = mine } }
      var (title, text) = readWindow(pid: a.processIdentifier)
      if elements.isEmpty && req["activate"] as? Bool != false {
        // Fenster zu oder abgelegt: App nach vorne holen. Programme auf Browser-Basis zeigen ihre Knöpfe erst auf Anfrage.
        if focusedWindow(a.processIdentifier) == nil { activate(a) }
        AXUIElementSetAttributeValue(AXUIElementCreateApplication(a.processIdentifier), "AXManualAccessibility" as CFString, kCFBooleanTrue)
        usleep(500_000)
        (title, text) = readWindow(pid: a.processIdentifier)
      }
      return ["ok": true, "title": title, "text": text, "count": elements.count]
    case "click", "doubleclick", "type", "scroll":
      let n = (req["nr"] as? Int) ?? Int("\(req["nr"] ?? "")") ?? 0
      guard let el = elements[n] else { return ["ok": false, "error": "Element [\(n)] gibt es nicht – erst „lesen“"] }
      switch cmd {
      case "scroll":
        let (_, f) = try locate(el)
        let was = before(elementsPid)
        Pointer.shared.show(center(f))
        try borrowMouse(center(f), elementsPid) { scroll(at: center(f), down: (req["dir"] as? String ?? "runter") != "hoch", amount: 6) }
        return ["ok": true, "effect": outcome(was)]
      case "type":
        return try type(el, req["text"] as? String ?? "", replace: req["replace"] as? Bool ?? true)
      default:
        return try click(el, double: cmd == "doubleclick")
      }
    case "key":
      guard let a = runningApp(req["app"] as? String ?? "") else { return ["ok": false, "error": "App läuft nicht – erst öffnen"] }
      try waitForQuietKeys()
      try bringToFront(a.processIdentifier)
      let was = before(a.processIdentifier)
      try pressKeys(req["keys"] as? String ?? "")
      return ["ok": true, "effect": outcome(was)]
    case "numbers":
      guard let a = runningApp(req["app"] as? String ?? "") else { return ["ok": false, "error": "App läuft nicht"] }
      return try showNumbers(a, seconds: req["seconds"] as? Double ?? 20)
    case "number":
      let n = req["nr"] as? Int ?? 0
      if badges.isEmpty { return ["ok": false, "error": "Es sind gerade keine Nummern zu sehen."] }
      guard let el = badges[n] else { return ["ok": false, "error": "Nummer \(n) gibt es nicht."] }
      if !(req["go"] as? Bool ?? false) { return ["ok": true, "label": el.label, "role": roleNames[el.role] ?? el.role] }
      badges = [:]
      Badges.shared.hide()
      let mine = (elementsPid, elementsWindow)
      defer { (elementsPid, elementsWindow) = mine }
      (elementsPid, elementsWindow) = (badgesPid, badgesWindow)
      return try click(el, double: false)
    case "screenshot", "crop", "mark", "clickat":
      guard let a = runningApp(req["app"] as? String ?? "") else { return ["ok": false, "error": "App läuft nicht"] }
      guard CGPreflightScreenCaptureAccess() else {
        return ["ok": false, "error": "Der Belvin Helfer hat noch keine Freigabe für „Bildschirmaufnahme“ (Systemeinstellungen → Datenschutz & Sicherheit)."]
      }
      let pid = a.processIdentifier
      let x = req["x"] as? Double ?? 0, y = req["y"] as? Double ?? 0
      let path = req["path"] as? String ?? ""
      if cmd != "screenshot" && !(x >= 0 && x <= 1000 && y >= 0 && y <= 1000) { return ["ok": false, "error": "Stelle liegt außerhalb des Fensters"] }
      switch cmd {
      case "screenshot":
        var shot = try? capture(pid: pid, maxSide: 1400)
        if shot == nil {
          activate(a)
          shot = try capture(pid: pid, maxSide: 1400)
        }
        try savePng(shot!.0, path)
        return ["ok": true, "width": shot!.0.width, "height": shot!.0.height]
      case "crop":
        // Nahaufnahme: dieselbe Frage noch einmal aus der Nähe
        let (img, win) = try capture(pid: pid, maxSide: 2800)
        let r = cutout(x, y, win, 380, 240)
        guard let c = crop(img, r, win) else { return ["ok": false, "error": "Stelle liegt außerhalb des Fensters"] }
        try savePng(c, path)
        return ["ok": true, "left": r.minX * 1000 / win.width, "top": r.minY * 1000 / win.height, "width": r.width * 1000 / win.width, "height": r.height * 1000 / win.height]
      case "mark":
        let (win, look) = try lookAt(pid, x, y)
        marked = (pid, win, x, y, look)
        Pointer.shared.show(CGPoint(x: win.minX + win.width * x / 1000, y: win.minY + win.height * y / 1000), seconds: 60)
        return ["ok": true]
      default:
        guard let m = marked, m.pid == pid, m.x == x, m.y == y else { return ["ok": false, "error": "Diese Stelle wurde nicht geprüft"] }
        marked = nil
        let p = CGPoint(x: m.window.minX + m.window.width * x / 1000, y: m.window.minY + m.window.height * y / 1000)
        try bringToFront(pid)
        let (win, look) = try lookAt(pid, x, y)
        guard abs(win.minX - m.window.minX) < 1, abs(win.minY - m.window.minY) < 1, win.size == m.window.size, differs(m.look, look) < 0.06 else {
          throw fail("Die Stelle sieht jetzt anders aus als vorhin – nichts geklickt.")
        }
        let was = before(pid)
        try borrowMouse(p, pid) { mouseClick(p) }
        Pointer.shared.show(p)
        return ["ok": true, "effect": outcome(was)]
      }
    default:
      return ["ok": false, "error": "Unbekannter Befehl \(cmd)"]
    }
  } catch {
    return ["ok": false, "error": error.localizedDescription]
  }
}

// ------------------------------------------------------------------ Belvin über allen Fenstern: Symbol, Menüleiste, Karte

/// Meldungen an Belvin (Auftrag, Stopp, Mikrofon …) – die App fragt mit „events“ nach und bekommt sie, sobald es eine gibt.
final class Events {
  static let shared = Events()
  private let q = DispatchQueue(label: "junels.events")
  private var list: [[String: Any]] = []
  private var waiter: (([String: Any]) -> Void)?
  private var turn = 0

  func add(_ e: [String: Any]) {
    q.async {
      self.list.append(e)
      self.flush()
    }
  }

  func wait(_ reply: @escaping ([String: Any]) -> Void) {
    q.async {
      self.waiter?(["ok": true, "events": [[String: Any]]()])
      self.waiter = reply
      self.turn += 1
      let mine = self.turn
      self.flush()
      self.q.asyncAfter(deadline: .now() + 20) {
        if self.turn == mine, let w = self.waiter {
          self.waiter = nil
          w(["ok": true, "events": [[String: Any]]()])
        }
      }
    }
  }

  private func flush() {
    guard let w = waiter, !list.isEmpty else { return }
    waiter = nil
    w(["ok": true, "events": list])
    list = []
  }
}

func rgb(_ v: Int) -> NSColor { NSColor(red: CGFloat(v >> 16 & 255) / 255, green: CGFloat(v >> 8 & 255) / 255, blue: CGFloat(v & 255) / 255, alpha: 1) }

/// Fenster, das Tasten annimmt, ohne dass dein Programm den Vordergrund verliert
final class KeyPanel: NSPanel {
  var onEscape: (() -> Void)?
  override var canBecomeKey: Bool { true }
  override func cancelOperation(_ sender: Any?) { onEscape?() }
}

final class PillButton: NSButton {
  private var go: (() -> Void)?
  convenience init(_ title: String, _ bg: NSColor, _ fg: NSColor, height: CGFloat = 40, left: Bool = false, _ go: @escaping () -> Void) {
    self.init(frame: .zero)
    self.go = go
    isBordered = false
    wantsLayer = true
    layer?.backgroundColor = bg.cgColor
    layer?.cornerRadius = height / 2
    let p = NSMutableParagraphStyle()
    p.alignment = left ? .left : .center
    if left { p.firstLineHeadIndent = 16 }
    attributedTitle = NSAttributedString(string: title, attributes: [.font: NSFont.systemFont(ofSize: 14, weight: left ? .regular : .semibold), .foregroundColor: fg, .paragraphStyle: p])
    setAccessibilityLabel(title)
    target = self
    action = #selector(run)
    translatesAutoresizingMaskIntoConstraints = false
    heightAnchor.constraint(equalToConstant: height).isActive = true
    if !left { widthAnchor.constraint(equalToConstant: attributedTitle.size().width + 36).isActive = true }
  }
  @objc private func run() { go?() }
  override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}

final class BubbleView: NSView {
  var image: NSImage?
  var onTap: (() -> Void)?
  var onMoved: (() -> Void)?
  private var from = NSPoint.zero
  private var moved = false
  override func draw(_ dirty: NSRect) {
    rgb(0x606777).setFill()
    NSBezierPath(ovalIn: bounds.insetBy(dx: 5, dy: 5)).fill()
    image?.draw(in: bounds.insetBy(dx: 13, dy: 13))
  }
  override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
  override func mouseDown(with e: NSEvent) {
    from = e.locationInWindow
    moved = false
  }
  override func mouseDragged(with e: NSEvent) {
    guard let w = window else { return }
    let p = NSEvent.mouseLocation
    if !moved && hypot(e.locationInWindow.x - from.x, e.locationInWindow.y - from.y) < 4 { return }
    moved = true
    w.setFrameOrigin(NSPoint(x: p.x - from.x, y: p.y - from.y))
  }
  override func mouseUp(with e: NSEvent) { moved ? onMoved?() : onTap?() }
  override func rightMouseDown(with e: NSEvent) { if let m = menu { NSMenu.popUpContextMenu(m, with: e, for: self) } }
  override func isAccessibilityElement() -> Bool { true }
  override func accessibilityRole() -> NSAccessibility.Role? { .button }
  override func accessibilityLabel() -> String? { "Belvin" }
  override func accessibilityPerformPress() -> Bool { onTap?(); return true }
}

let lockedApps = try! NSRegularExpression(
  pattern: "bank|banking|sparkasse|raiffeisen|erste|bawag|volksbank|n26|revolut|wise|paypal|klarna|wallet|pay\\b|\\.pay|crypto|coinbase|binance|trade|broker|"
    + "amazon|ebay|shop|store|zalando|booking|airbnb|ticket|systempreferences|keychain|passwords|1password|bitwarden", options: .caseInsensitive)

final class Float: NSObject, NSTextFieldDelegate {
  static let shared = Float()
  private(set) var on = false
  var working: Bool { mode == "step" }
  private var look: NSImage?
  private var english = false
  private var bubble: NSPanel?
  private var item: NSStatusItem?
  private var card: KeyPanel?
  private var mode = ""
  private var steps: [String] = []
  private var field: NSTextField?
  private var pendingAsk: (([String: Any]) -> Void)?
  private var seen: [String: Any] = [:]
  private var hideStep: Timer?

  private func t(_ de: String, _ en: String) -> String { english ? en : de }
  private let white = NSColor.white, ink = rgb(0x2B2416), yellow = rgb(0xF0D08A), mint = rgb(0xB4D9C9), ground = rgb(0x565D6C), tile = rgb(0x606777), well = rgb(0x434956)

  func setLook(_ data: Data?, _ lang: String) {
    if let d = data, let i = NSImage(data: d) { look = i }
    english = lang == "en"
    (bubble?.contentView as? BubbleView)?.image = look
    bubble?.contentView?.needsDisplay = true
    if let i = item { icon(i) }
  }

  private func icon(_ i: NSStatusItem) {
    guard let l = look?.copy() as? NSImage else {
      i.button?.title = "B"
      return
    }
    l.size = NSSize(width: 20, height: 20)
    i.button?.image = l
  }

  func set(_ v: Bool) {
    on = v
    if v && item == nil {
      let i = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
      icon(i)
      i.button?.target = self
      i.button?.action = #selector(fromBar)
      i.button?.setAccessibilityLabel("Belvin")
      item = i
    }
    if !v, let i = item {
      NSStatusBar.system.removeStatusItem(i)
      item = nil
    }
    if v && bubble == nil { makeBubble() }
    if !v {
      bubble?.orderOut(nil)
      bubble = nil
      close()
    }
    arrange()
  }

  @objc private func fromBar() { mode.isEmpty ? openMenu() : (mode == "menu" || mode == "result" ? close() : ()) }

  private func makeBubble() {
    let s: CGFloat = 76
    let v = BubbleView(frame: NSRect(x: 0, y: 0, width: s, height: s))
    v.image = look
    v.onTap = { self.openMenu() }
    v.onMoved = {
      if let o = self.bubble?.frame.origin { UserDefaults.standard.set([Double(o.x), Double(o.y)], forKey: "bubble") }
    }
    let m = NSMenu()
    for (title, sel) in [(t("Belvin öffnen", "Open Belvin"), #selector(openApp)), (t("Symbol ausblenden", "Hide icon"), #selector(hideAll))] {
      let i = NSMenuItem(title: title, action: sel, keyEquivalent: "")
      i.target = self
      m.addItem(i)
    }
    v.menu = m
    let vis = NSScreen.main?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1200, height: 800)
    var o = NSPoint(x: vis.maxX - s - 22, y: vis.minY + 22)
    if let a = UserDefaults.standard.array(forKey: "bubble") as? [Double], a.count == 2 {
      let p = NSPoint(x: a[0], y: a[1])
      if NSScreen.screens.contains(where: { $0.visibleFrame.contains(NSPoint(x: p.x + s / 2, y: p.y + s / 2)) }) { o = p }
    }
    let p = overlayPanel(NSRect(origin: o, size: NSSize(width: s, height: s)), v)
    p.ignoresMouseEvents = false
    p.level = .floating
    p.hasShadow = true
    bubble = p
  }

  @objc func openApp() {
    guard let a = NSRunningApplication(processIdentifier: parentPid), let u = a.bundleURL else { return }
    let c = NSWorkspace.OpenConfiguration()
    c.activates = true
    NSWorkspace.shared.openApplication(at: u, configuration: c, completionHandler: nil)
  }

  @objc private func hideAll() {
    set(false)
    Events.shared.add(["type": "hidden"])
  }

  /// In Belvin selbst ist das Symbol weg – dort sitzt er schon im Fenster.
  func arrange() {
    guard let b = bubble else { return }
    let own = NSWorkspace.shared.frontmostApplication.map { $0.processIdentifier == parentPid } ?? false
    if on && !own { b.orderFrontRegardless() } else { b.orderOut(nil) }
  }

  // ---- Karte

  private func label(_ s: String, _ size: CGFloat, bold: Bool = false, color: NSColor = .white, width: CGFloat = 0) -> NSTextField {
    let l = NSTextField(wrappingLabelWithString: s)
    l.font = .systemFont(ofSize: size, weight: bold ? .semibold : .regular)
    l.textColor = color
    l.isSelectable = false
    if width > 0 { l.preferredMaxLayoutWidth = width }
    return l
  }

  private func figure(_ s: CGFloat) -> NSView {
    let v = NSImageView()
    v.image = look
    v.imageScaling = .scaleProportionallyUpOrDown
    v.translatesAutoresizingMaskIntoConstraints = false
    v.widthAnchor.constraint(equalToConstant: s).isActive = true
    v.heightAnchor.constraint(equalToConstant: s).isActive = true
    return v
  }

  private func row(_ v: [NSView], _ gap: CGFloat = 8) -> NSStackView {
    let s = NSStackView(views: v)
    s.orientation = .horizontal
    s.alignment = .centerY
    s.spacing = gap
    return s
  }

  private let inner: CGFloat = 336

  private func show(_ name: String, _ views: [NSView], key: Bool = false) {
    hideStep?.invalidate()
    card?.orderOut(nil)
    let col = NSStackView(views: views)
    col.orientation = .vertical
    col.alignment = .leading
    col.spacing = 10
    col.edgeInsets = NSEdgeInsets(top: 18, left: 18, bottom: 18, right: 18)
    col.translatesAutoresizingMaskIntoConstraints = false
    let box = NSView()
    box.wantsLayer = true
    box.layer?.backgroundColor = ground.cgColor
    box.layer?.cornerRadius = 26
    box.addSubview(col)
    NSLayoutConstraint.activate([
      col.leadingAnchor.constraint(equalTo: box.leadingAnchor), col.trailingAnchor.constraint(equalTo: box.trailingAnchor),
      col.topAnchor.constraint(equalTo: box.topAnchor), col.bottomAnchor.constraint(equalTo: box.bottomAnchor),
      col.widthAnchor.constraint(equalToConstant: inner + 36),
    ])
    let size = box.fittingSize
    let vis = (bubble?.screen ?? NSScreen.main)?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1200, height: 800)
    // über dem Symbol; hat es oben keinen Platz, darunter
    let b = bubble?.frame ?? NSRect(x: vis.maxX - 98, y: vis.minY + 22, width: 76, height: 76)
    var y = b.maxY + 6
    if y + size.height > vis.maxY { y = max(vis.minY + 8, b.minY - size.height - 6) }
    let x = min(max(vis.minX + 8, b.maxX - size.width - 4), vis.maxX - size.width - 8)
    let p = KeyPanel(contentRect: NSRect(x: x, y: y, width: size.width, height: size.height), styleMask: [.nonactivatingPanel, .borderless], backing: .buffered, defer: false)
    p.level = .statusBar
    p.isOpaque = false
    p.backgroundColor = .clear
    p.hasShadow = true
    p.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
    p.contentView = box
    p.onEscape = { [weak self] in self?.close() }
    card = p
    mode = name
    if key { p.makeKeyAndOrderFront(nil) } else { p.orderFrontRegardless() }
  }

  func close() {
    card?.orderOut(nil)
    card = nil
    mode = ""
    field = nil
    steps = []
    if let d = pendingAsk {
      pendingAsk = nil
      d(["ok": true, "answer": "no"])
    }
  }

  private func input(_ hint: String, _ text: String, _ side: NSView) -> NSView {
    let f = NSTextField(string: text)
    f.isBordered = false
    f.drawsBackground = false
    f.focusRingType = .none
    f.font = .systemFont(ofSize: 15)
    f.textColor = white
    f.placeholderAttributedString = NSAttributedString(string: hint, attributes: [.font: NSFont.systemFont(ofSize: 15), .foregroundColor: rgb(0xDDE1E8)])
    f.target = self
    f.action = #selector(submitField)
    field = f
    let r = row([f, side])
    r.wantsLayer = true
    r.layer?.backgroundColor = well.cgColor
    r.layer?.cornerRadius = 28
    r.edgeInsets = NSEdgeInsets(top: 8, left: 18, bottom: 8, right: 8)
    r.translatesAutoresizingMaskIntoConstraints = false
    r.widthAnchor.constraint(equalToConstant: inner).isActive = true
    r.heightAnchor.constraint(equalToConstant: 56).isActive = true
    return r
  }

  func openMenu(_ text: String = "") {
    let front = NSWorkspace.shared.frontmostApplication.flatMap { isOwn($0) ? nil : $0 } ?? lastFront
    let name = front?.localizedName ?? "", id = front?.bundleIdentifier ?? ""
    let all = "\(name) \(id)"
    let shut = lockedApps.firstMatch(in: all, range: NSRange(all.startIndex..., in: all)) != nil
    if text.isEmpty {
      seen = ["app": shut ? "" : name, "id": shut ? "" : id, "screen": ""]
      if !shut, let a = front, AXIsProcessTrusted() {
        work.async {
          let mine = (elements, elementsPid, elementsWindow)
          let (title, body) = readWindow(pid: a.processIdentifier, maxItems: 160)
          (elements, elementsPid, elementsWindow) = mine
          DispatchQueue.main.async { self.seen["screen"] = String("\(title)\n\(body)".prefix(9000)) }
        }
      }
    }
    var v: [NSView] = [row([figure(36), label(t("Was soll ich hier tun?", "What should I do here?"), 16, bold: true)], 12)]
    if shut {
      v.append(label(t("Dieses Programm lese ich nicht mit: Bank, Bezahlen, Shops und Kennwörter sind gesperrt.", "I don't read this app: banking, payment, shops and passwords are off limits."), 13, width: inner))
    } else if text.isEmpty {
      let ideas = [
        (t("Das hier zusammenfassen", "Summarise this"), t("Fass zusammen, was gerade auf dem Bildschirm steht.", "Summarise what is on the screen right now.")),
        (t("Termin oder Erinnerung daraus machen", "Turn this into an event or reminder"), t("Mach aus dem, was auf dem Bildschirm steht, einen Termin oder eine Erinnerung.", "Turn what is on the screen into an event or reminder.")),
      ]
      for (a, b) in ideas {
        let p = PillButton(a, tile, white, height: 44, left: true) { self.submit(b) }
        p.widthAnchor.constraint(equalToConstant: inner).isActive = true
        v.append(p)
      }
    }
    let mic = PillButton(t("Sprechen", "Speak"), mint, rgb(0x16261F)) {
      if let s = self.field?.stringValue, !s.trimmingCharacters(in: .whitespaces).isEmpty { return self.submit(s) }
      self.listening("")
      Events.shared.add(["type": "mic"])
    }
    v.append(input(t("Schreib oder sprich …", "Type or speak …"), text, mic))
    show("menu", v, key: true)
    card?.makeFirstResponder(field)
    field?.currentEditor()?.selectedRange = NSRange(location: (text as NSString).length, length: 0)
  }

  @objc private func submitField() {
    let s = field?.stringValue ?? ""
    if mode == "change" { return finishAsk("change", s) }
    submit(s)
  }

  private func submit(_ s: String) {
    let x = s.trimmingCharacters(in: .whitespacesAndNewlines)
    if x.isEmpty { return }
    close()
    step(t("Belvin denkt nach …", "Belvin is thinking …"))
    // wartet auf das Lesen des Fensters
    work.async { DispatchQueue.main.async { Events.shared.add(["type": "prompt", "text": x].merging(self.seen) { a, _ in a }) } }
  }

  func listening(_ text: String) {
    show("listen", [
      row([figure(40), label(text.isEmpty ? t("Ich höre zu …", "I'm listening …") : text, 16, bold: true)], 12),
      row([PillButton(t("Fertig", "Done"), mint, rgb(0x16261F)) { Events.shared.add(["type": "micdone"]) },
           PillButton(t("Abbrechen", "Cancel"), tile, white) { Events.shared.add(["type": "miccancel"]); self.close() }]),
    ])
  }

  func step(_ text: String) {
    if text.isEmpty { return idle() }
    if ["ask", "change", "listen", "menu"].contains(mode) { return }
    if steps.last != text { steps.append(text) }
    let shown = Array(steps.suffix(4))
    let keep = steps
    var v: [NSView] = []
    for (i, s) in shown.enumerated() {
      let last = i == shown.count - 1
      v.append(row([label(last ? "✦" : "✓", 14, bold: true, color: last ? yellow : mint), label(s, 14, bold: last, width: inner - 30)], 10))
    }
    v.append(row([PillButton(t("Stopp", "Stop"), yellow, ink) { self.stop() }, label(t("Esc stoppt auch", "Esc stops too"), 13)], 12))
    show("step", v)
    steps = keep
    hideStep = Timer.scheduledTimer(withTimeInterval: 240, repeats: false) { _ in self.idle() }
  }

  func stop() {
    abortedUntil = Date().addingTimeInterval(15)
    Pointer.shared.hide()
    Events.shared.add(["type": "stop"])
    close()
  }

  func idle() { if mode == "step" { close() } }

  func ask(_ req: [String: Any], _ done: @escaping ([String: Any]) -> Void) {
    close()
    if Date() < abortedUntil { return done(["ok": true, "answer": "no"]) }
    var b = [PillButton(req["yes"] as? String ?? t("Ja, ausführen", "Yes, do it"), yellow, ink) { self.finishAsk("yes", "") }]
    if req["change"] as? Bool == true {
      b.append(PillButton(t("Ändern", "Change"), rgb(0x707788), white) {
        let d = self.pendingAsk
        self.pendingAsk = nil
        let go = PillButton(self.t("Weiter", "Continue"), self.yellow, self.ink) { self.finishAsk("change", self.field?.stringValue ?? "") }
        self.show("change", [self.input(self.t("Was soll anders sein?", "What should be different?"), "", go)], key: true)
        self.pendingAsk = d
        self.card?.makeFirstResponder(self.field)
      })
    }
    b.append(PillButton(t("Nein", "No"), ground, white) { self.finishAsk("no", "") })
    show("ask", [row([figure(36), label(req["text"] as? String ?? "", 15, bold: true, width: inner - 50)], 12), row(b)])
    pendingAsk = done
  }

  private func finishAsk(_ a: String, _ text: String) {
    let d = pendingAsk
    pendingAsk = nil
    close()
    d?(["ok": true, "answer": a, "text": text])
  }

  func result(_ text: String) {
    if ["ask", "change", "listen", "menu"].contains(mode) { return }
    close()
    if text.isEmpty { return }
    let body = label(String(text.prefix(1400)), 14, width: inner)
    show("result", [body, row([PillButton(t("Danke", "Thanks"), yellow, ink) { self.close() },
                               PillButton(t("In Belvin öffnen", "Open in Belvin"), rgb(0x707788), white) { self.close(); self.openApp() }])])
  }
}

/// Befehle rund um Symbol und Karte; true = beantwortet (manche erst später)
func floatCommand(_ req: [String: Any], _ reply: @escaping ([String: Any]) -> Void) -> Bool {
  guard !token.isEmpty, (req["token"] as? String) == token else { return false }
  let ui = Float.shared
  func onMain(_ f: @escaping () -> Void) -> Bool {
    DispatchQueue.main.async {
      f()
      reply(["ok": true])
    }
    return true
  }
  switch req["cmd"] as? String ?? "" {
  case "events":
    Events.shared.wait(reply)
    return true
  case "look":
    let d = Data(base64Encoded: req["png"] as? String ?? "")
    return onMain { ui.setLook(d, req["lang"] as? String ?? "de") }
  case "float":
    return onMain { ui.set(req["on"] as? Bool ?? false) }
  case "ask":
    DispatchQueue.main.async { ui.ask(req, reply) }
    return true
  case "result":
    return onMain { ui.result(req["text"] as? String ?? "") }
  case "listening":
    return onMain { ui.listening(req["text"] as? String ?? "") }
  case "heard":
    return onMain { ui.openMenu(req["text"] as? String ?? "") }
  case "fresh":
    return onMain { abortedUntil = .distantPast }
  default:
    return false
  }
}

// ------------------------------------------------------------------ Lokaler Server (nur 127.0.0.1)

func serve(_ c: NWConnection) {
  var buf = Data()
  func receive() {
    c.receive(minimumIncompleteLength: 1, maximumLength: 1 << 20) { data, _, done, err in
      if let d = data { buf.append(d) }
      while let nl = buf.firstIndex(of: 10) {
        let line = buf.subdata(in: buf.startIndex..<nl)
        buf.removeSubrange(buf.startIndex...nl)
        work.async {
          let send = { (out: [String: Any]) in
            var resp = (try? JSONSerialization.data(withJSONObject: out)) ?? Data("{\"ok\":false}".utf8)
            resp.append(10)
            c.send(content: resp, completion: .contentProcessed { _ in })
          }
          guard let obj = try? JSONSerialization.jsonObject(with: line) as? [String: Any] else { return send(["ok": false, "error": "Ungültige Anfrage"]) }
          if !floatCommand(obj, send) { send(handle(obj)) }
        }
      }
      if done || err != nil { c.cancel() } else { receive() }
    }
  }
  c.start(queue: .global())
  receive()
}

func startListening() {
  keepListener?.cancel()
  keepListener = nil
  do {
    let params = NWParameters.tcp
    params.requiredLocalEndpoint = NWEndpoint.hostPort(host: "127.0.0.1", port: NWEndpoint.Port(rawValue: port)!)
    params.allowLocalEndpointReuse = true
    let listener = try NWListener(using: params)
    listener.newConnectionHandler = { conn in serve(conn) }
    listener.stateUpdateHandler = { s in
      if case .failed = s { exit(3) }
    }
    listener.start(queue: .global())
    keepListener = listener // am Leben halten (sonst gibt ARC den Listener frei)
  } catch {
    exit(3)
  }
}

final class UrlHandler: NSObject {
  @objc func handle(_ event: NSAppleEventDescriptor, withReply reply: NSAppleEventDescriptor) {
    guard let s = event.paramDescriptor(forKeyword: AEKeyword(keyDirectObject))?.stringValue,
          let c = URLComponents(string: s), c.scheme == "junels-helfer" else { return }
    var q: [String: String] = [:]
    for i in c.queryItems ?? [] { q[i.name] = i.value ?? "" }
    let sender = event.attributeDescriptor(forKeyword: AEKeyword(keySenderPIDAttr))?.int32Value ?? 0
    let parent = pid_t(q["parent"] ?? "") ?? 0
    // Nur Belvin darf den Helfer einrichten
    guard isJunels(sender) || isJunels(parent) else {
      NSLog("Belvin Helfer: Start von fremdem Programm abgelehnt")
      return
    }
    if c.host == "quit" { exit(0) }
    guard let p = UInt16(q["port"] ?? ""), let t = q["token"], t.count >= 16 else { return }
    port = p
    token = t
    parentPid = parent
    lastCommand = Date()
    startListening()
  }
}
let urlHandler = UrlHandler()
NSAppleEventManager.shared().setEventHandler(urlHandler, andSelector: #selector(UrlHandler.handle(_:withReply:)),
                                             forEventClass: AEEventClass(kInternetEventClass), andEventID: AEEventID(kAEGetURL))

// Aufräumen: Belvin beendet → Helfer auch; 30 Minuten ohne Auftrag → beenden
Timer.scheduledTimer(withTimeInterval: 5, repeats: true) { _ in
  if parentPid > 0 && kill(parentPid, 0) != 0 { exit(0) }
  if keepListener == nil && Date().timeIntervalSince(lastCommand) > 60 { exit(0) } // nie eingerichtet
  if !Float.shared.on && Date().timeIntervalSince(lastCommand) > 1800 { exit(0) }
}

#if SELFTEST
// Nur für den Prüflauf (scripts/macos/helper/test): Anschluss und Schlüssel aus der Umgebung, ohne Prüfung der Signatur
port = UInt16(ProcessInfo.processInfo.environment["PORT"] ?? "") ?? 0
token = ProcessInfo.processInfo.environment["TOKEN"] ?? ""
startListening()
#endif

app.run()
