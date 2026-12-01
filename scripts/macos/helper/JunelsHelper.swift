// Junels Helfer – bedient den Mac für Junels (Computer Use): Fenster lesen, klicken, tippen, Tasten, Bildschirmfoto.
// Läuft OHNE Sandbox als eigenes Programm, damit Junels selbst in der Sandbox bleiben kann.
// Nur Junels darf ihn benutzen: lokale Verbindung (127.0.0.1) mit geheimem Schlüssel, den Junels beim Start übergibt.
// Endet, wenn Junels endet, auf Befehl „quit“ oder nach 30 Minuten ohne Auftrag.
// Esc (während Junels steuert) bricht ab: danach lehnt der Helfer 15 Sekunden lang jede Aktion ab.

import AppKit
import ApplicationServices
import Carbon
import Foundation
import Network
import ScreenCaptureKit
import Security
import CommonCrypto

// ------------------------------------------------------------------ Start
// Junels (Sandbox) kann keine Startparameter übergeben – es öffnet stattdessen
// junels-helfer://start?port=…&token=…&parent=… mit diesem Programm. Angenommen wird das nur von Junels selbst:
// Absender-Prozess (bzw. „parent“) muss die Kennung io.t24.offlineAgent haben und mit demselben Zertifikat signiert sein.

var port: UInt16 = 0
var token = ""
var parentPid: pid_t = 0

/// SHA-1 des eigenen Signatur-Zertifikats (gleiches Zertifikat wie Junels).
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

/// Ist [pid] Junels mit unserem Zertifikat?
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

// ------------------------------------------------------------------ Hinweis-Leiste „Junels steuert“

final class Banner {
  static let shared = Banner()
  private var panel: NSPanel?
  private var hideTimer: Timer?

  func show() {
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
        v.state = .active
        v.wantsLayer = true
        v.layer?.cornerRadius = 17
        let label = NSTextField(labelWithString: "Junels steuert den Mac – Esc bricht ab")
        label.font = .systemFont(ofSize: 13, weight: .medium)
        label.textColor = .white
        label.alignment = .center
        label.frame = NSRect(x: 0, y: 8, width: w, height: 18)
        v.addSubview(label)
        p.contentView = v
        self.panel = p
      }
      self.panel?.orderFrontRegardless()
      self.hideTimer?.invalidate()
      self.hideTimer = Timer.scheduledTimer(withTimeInterval: 12, repeats: false) { _ in self.hide() }
    }
  }

  func hide() {
    DispatchQueue.main.async {
      self.hideTimer?.invalidate()
      self.panel?.orderOut(nil)
    }
  }
}

// Esc: sofort abbrechen (globaler Tastatur-Monitor braucht die Bedienungshilfen-Freigabe)
NSEvent.addGlobalMonitorForEvents(matching: .keyDown) { e in
  if e.keyCode == 53, Date().timeIntervalSince(lastCommand) < 20 {
    abortedUntil = Date().addingTimeInterval(15)
    Banner.shared.hide()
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

func readWindow(pid: pid_t, maxItems: Int = 140) -> (String, String) {
  let axApp = AXUIElementCreateApplication(pid)
  var win = attr(axApp, kAXFocusedWindowAttribute)
  if win == nil, let ws = attr(axApp, kAXWindowsAttribute) as? [AXUIElement], let w = ws.first { win = w }
  guard let w = win else { return ("", "Kein Fenster gefunden – ist die App geöffnet und im Vordergrund?") }
  let window = w as! AXUIElement
  let title = str(window, kAXTitleAttribute)
  elements = [:]
  elementsPid = pid
  var lines: [String] = []
  var visited = 0
  var n = 0
  var seenText = Set<String>()
  func walk(_ e: AXUIElement, _ depth: Int) {
    if n >= maxItems || visited > 2500 || depth > 30 { return }
    visited += 1
    let role = str(e, kAXRoleAttribute)
    let sub = str(e, kAXSubroleAttribute)
    let f = frame(e)
    let visible = f.width > 1 && f.height > 1
    var label = str(e, kAXTitleAttribute)
    if label.isEmpty { label = str(e, kAXDescriptionAttribute) }
    let value = role == "AXStaticText" || role == "AXTextField" || role == "AXTextArea" || role == "AXSearchField" || role == "AXComboBox"
      || role == "AXCheckBox" || role == "AXRadioButton" || role == "AXSlider" || role == "AXPopUpButton"
      ? str(e, kAXValueAttribute) : ""
    let placeholder = str(e, "AXPlaceholderValue")
    let secure = sub == "AXSecureTextField"
    let isInteractive = interactive.contains(role)
    let isText = (role == "AXStaticText" || role == "AXHeading") && !(value.isEmpty && label.isEmpty)
    if visible && (isInteractive || isText) {
      var text = label
      if role == "AXStaticText" { text = value.isEmpty ? label : value }
      let enabled = (attr(e, kAXEnabledAttribute) as? Bool) ?? true
      if isText && !isInteractive {
        let t = String(text.prefix(160))
        if !t.isEmpty && !seenText.contains(t) {
          seenText.insert(t)
          lines.append("  · \(t)")
        }
      } else if isInteractive && (role != "AXRow" && role != "AXCell" || !label.isEmpty || !value.isEmpty) {
        n += 1
        elements[n] = Element(ax: e, role: role, label: text.isEmpty ? placeholder : text, frame: f, secure: secure)
        var d = "[\(n)] \(secure ? "Passwortfeld (gesperrt)" : (roleNames[role] ?? role))"
        if !text.isEmpty { d += " „\(String(text.prefix(80)))“" }
        if !placeholder.isEmpty && text.isEmpty { d += " (Hinweis: \(String(placeholder.prefix(60))))" }
        if !value.isEmpty && !secure && role != "AXStaticText" && value != text { d += " = „\(String(value.prefix(120)))“" }
        if !enabled { d += " (inaktiv)" }
        lines.append(d)
      }
    }
    if let kids = attr(e, kAXChildrenAttribute) as? [AXUIElement] {
      for k in kids { walk(k, depth + 1) }
    }
  }
  walk(window, 0)
  if n >= maxItems { lines.append("… (weitere Elemente gekürzt – scrollen oder genauer lesen)") }
  return (title, lines.joined(separator: "\n"))
}

// ------------------------------------------------------------------ Maus & Tastatur

func center(_ r: CGRect) -> CGPoint { CGPoint(x: r.midX, y: r.midY) }

func mouseClick(_ p: CGPoint, double: Bool = false) {
  let src = CGEventSource(stateID: .hidSystemState)
  CGEvent(mouseEventSource: src, mouseType: .mouseMoved, mouseCursorPosition: p, mouseButton: .left)?.post(tap: .cghidEventTap)
  usleep(40_000)
  for i in 1...(double ? 2 : 1) {
    let d = CGEvent(mouseEventSource: src, mouseType: .leftMouseDown, mouseCursorPosition: p, mouseButton: .left)
    let u = CGEvent(mouseEventSource: src, mouseType: .leftMouseUp, mouseCursorPosition: p, mouseButton: .left)
    d?.setIntegerValueField(.mouseEventClickState, value: Int64(i))
    u?.setIntegerValueField(.mouseEventClickState, value: Int64(i))
    d?.post(tap: .cghidEventTap)
    usleep(30_000)
    u?.post(tap: .cghidEventTap)
    usleep(60_000)
  }
}

func typeText(_ text: String) {
  let src = CGEventSource(stateID: .hidSystemState)
  let units = Array(text.utf16)
  var i = 0
  while i < units.count {
    let chunk = Array(units[i..<min(i + 16, units.count)])
    let down = CGEvent(keyboardEventSource: src, virtualKey: 0, keyDown: true)
    let up = CGEvent(keyboardEventSource: src, virtualKey: 0, keyDown: false)
    chunk.withUnsafeBufferPointer { b in
      down?.keyboardSetUnicodeString(stringLength: chunk.count, unicodeString: b.baseAddress)
      up?.keyboardSetUnicodeString(stringLength: chunk.count, unicodeString: b.baseAddress)
    }
    down?.post(tap: .cghidEventTap)
    up?.post(tap: .cghidEventTap)
    usleep(25_000)
    i += 16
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
    throw NSError(domain: "junels", code: 4, userInfo: [NSLocalizedDescriptionKey: "Programme beenden (⌘Q) macht Junels nicht"])
  }
  let src = CGEventSource(stateID: .hidSystemState)
  let d = CGEvent(keyboardEventSource: src, virtualKey: k, keyDown: true)
  let u = CGEvent(keyboardEventSource: src, virtualKey: k, keyDown: false)
  d?.flags = flags
  u?.flags = flags
  d?.post(tap: .cghidEventTap)
  usleep(30_000)
  u?.post(tap: .cghidEventTap)
}

func keyCodeIs(_ k: CGKeyCode, _ ch: Character) -> Bool { keyCode(for: ch) == k }

func scroll(at p: CGPoint, down: Bool, amount: Int32) {
  let src = CGEventSource(stateID: .hidSystemState)
  CGEvent(mouseEventSource: src, mouseType: .mouseMoved, mouseCursorPosition: p, mouseButton: .left)?.post(tap: .cghidEventTap)
  usleep(30_000)
  CGEvent(scrollWheelEvent2Source: src, units: .line, wheelCount: 1, wheel1: down ? -amount : amount, wheel2: 0, wheel3: 0)?
    .post(tap: .cghidEventTap)
}

// ------------------------------------------------------------------ Apps

func runningApp(_ id: String) -> NSRunningApplication? {
  let q = id.lowercased()
  let apps = NSWorkspace.shared.runningApplications.filter { $0.activationPolicy == .regular }
  return apps.first { $0.bundleIdentifier?.lowercased() == q }
    ?? apps.first { ($0.localizedName ?? "").lowercased() == q }
}

func activate(_ a: NSRunningApplication) {
  if #available(macOS 14.0, *) { a.activate() } else { a.activate(options: [.activateIgnoringOtherApps]) }
  usleep(250_000)
}

// ------------------------------------------------------------------ Bildschirmfoto (nur das Fenster der App)

func screenshot(pid: pid_t, to path: String) throws -> CGSize {
  guard #available(macOS 14.0, *) else {
    throw NSError(domain: "junels", code: 5, userInfo: [NSLocalizedDescriptionKey: "Bildschirmfoto braucht macOS 14 oder neuer"])
  }
  let sem = DispatchSemaphore(value: 0)
  var result: Result<CGSize, Error> = .failure(NSError(domain: "junels", code: 6, userInfo: [NSLocalizedDescriptionKey: "Zeitüberschreitung"]))
  Task {
    do {
      let content = try await SCShareableContent.excludingDesktopWindows(true, onScreenWindowsOnly: true)
      let wins = content.windows.filter { $0.owningApplication?.processID == pid && $0.frame.width > 80 && $0.frame.height > 80 }
      guard let w = wins.max(by: { $0.frame.width * $0.frame.height < $1.frame.width * $1.frame.height }) else {
        throw NSError(domain: "junels", code: 7, userInfo: [NSLocalizedDescriptionKey: "Kein sichtbares Fenster der App"])
      }
      let cfg = SCStreamConfiguration()
      // nicht größer als nötig: das Bildmodell rechnet sonst lange
      let scale = min(1.0, 1400.0 / max(w.frame.width, w.frame.height))
      cfg.width = Int(w.frame.width * scale * 2) / 2
      cfg.height = Int(w.frame.height * scale * 2) / 2
      let img = try await SCScreenshotManager.captureImage(contentFilter: SCContentFilter(desktopIndependentWindow: w), configuration: cfg)
      let rep = NSBitmapImageRep(cgImage: img)
      guard let png = rep.representation(using: .png, properties: [:]) else { throw NSError(domain: "junels", code: 8) }
      try png.write(to: URL(fileURLWithPath: path))
      result = .success(CGSize(width: img.width, height: img.height))
    } catch {
      result = .failure(error)
    }
    sem.signal()
  }
  _ = sem.wait(timeout: .now() + 10)
  return try result.get()
}

// ------------------------------------------------------------------ Befehle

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
  lastCommand = Date()
  if Date() < abortedUntil { return ["ok": false, "error": "Vom Nutzer mit Esc abgebrochen – Junels hört auf."] }
  if cmd == "done" {
    Banner.shared.hide()
    return ["ok": true]
  }
  guard AXIsProcessTrusted() else {
    return ["ok": false, "error": "Der Junels Helfer hat noch keine Freigabe für „Bedienungshilfen“ (Systemeinstellungen → Datenschutz & Sicherheit → Bedienungshilfen)."]
  }
  Banner.shared.show()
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
      if req["activate"] as? Bool ?? true { activate(a) }
      let (title, text) = readWindow(pid: a.processIdentifier)
      return ["ok": true, "title": title, "text": text, "count": elements.count]
    case "click", "doubleclick", "type", "focus", "scroll":
      let n = (req["nr"] as? Int) ?? Int("\(req["nr"] ?? "")") ?? 0
      guard let el = elements[n] else { return ["ok": false, "error": "Element [\(n)] gibt es nicht – erst „lesen“"] }
      if let a = NSRunningApplication(processIdentifier: elementsPid) { activate(a) }
      switch cmd {
      case "click", "doubleclick":
        var names: CFArray?
        AXUIElementCopyActionNames(el.ax, &names)
        let acts = (names as? [String]) ?? []
        if cmd == "click", acts.contains(kAXPressAction), AXUIElementPerformAction(el.ax, kAXPressAction as CFString) == .success {
          // ok
        } else {
          mouseClick(center(el.frame), double: cmd == "doubleclick")
        }
        usleep(500_000)
        return ["ok": true, "label": el.label, "role": el.role]
      case "focus":
        AXUIElementSetAttributeValue(el.ax, kAXFocusedAttribute as CFString, kCFBooleanTrue)
        return ["ok": true]
      case "scroll":
        scroll(at: center(el.frame), down: (req["dir"] as? String ?? "runter") != "hoch", amount: 6)
        usleep(300_000)
        return ["ok": true]
      default: // type
        if el.secure { return ["ok": false, "error": "Passwortfelder füllt Junels nie aus – das machst du selbst."] }
        let text = req["text"] as? String ?? ""
        if AXUIElementSetAttributeValue(el.ax, kAXFocusedAttribute as CFString, kCFBooleanTrue) != .success {
          mouseClick(center(el.frame))
        }
        usleep(150_000)
        if req["replace"] as? Bool ?? true {
          try? pressKeys("cmd+a")
          usleep(80_000)
        }
        typeText(text)
        usleep(200_000)
        return ["ok": true, "label": el.label]
      }
    case "key":
      try pressKeys(req["keys"] as? String ?? "")
      usleep(350_000)
      return ["ok": true]
    case "screenshot":
      guard let a = runningApp(req["app"] as? String ?? "") else { return ["ok": false, "error": "App läuft nicht"] }
      guard CGPreflightScreenCaptureAccess() else {
        return ["ok": false, "error": "Der Junels Helfer hat noch keine Freigabe für „Bildschirmaufnahme“ (Systemeinstellungen → Datenschutz & Sicherheit)."]
      }
      activate(a)
      let size = try screenshot(pid: a.processIdentifier, to: req["path"] as? String ?? "")
      return ["ok": true, "width": Int(size.width), "height": Int(size.height)]
    default:
      return ["ok": false, "error": "Unbekannter Befehl \(cmd)"]
    }
  } catch {
    return ["ok": false, "error": error.localizedDescription]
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
          var out: [String: Any]
          if let obj = try? JSONSerialization.jsonObject(with: line) as? [String: Any] {
            out = handle(obj)
          } else {
            out = ["ok": false, "error": "Ungültige Anfrage"]
          }
          var resp = (try? JSONSerialization.data(withJSONObject: out)) ?? Data("{\"ok\":false}".utf8)
          resp.append(10)
          c.send(content: resp, completion: .contentProcessed { _ in })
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
    // Nur Junels darf den Helfer einrichten
    guard isJunels(sender) || isJunels(parent) else {
      NSLog("Junels Helfer: Start von fremdem Programm abgelehnt")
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

// Aufräumen: Junels beendet → Helfer auch; 30 Minuten ohne Auftrag → beenden
Timer.scheduledTimer(withTimeInterval: 5, repeats: true) { _ in
  if parentPid > 0 && kill(parentPid, 0) != 0 { exit(0) }
  if keepListener == nil && Date().timeIntervalSince(lastCommand) > 60 { exit(0) } // nie eingerichtet
  if Date().timeIntervalSince(lastCommand) > 1800 { exit(0) }
}

app.run()
