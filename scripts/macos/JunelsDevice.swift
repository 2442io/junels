/// Belvin in der Menüleiste: von überall einen Auftrag geben – per Klick oder mit ⌃⌥J.
final class JunelsMenuBar: NSObject {
  static let shared = JunelsMenuBar()
  private var item: NSStatusItem?
  private var hotKey: EventHotKeyRef?

  func install() {
    if item != nil { return }
    let it = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
    it.button?.image = JunelsMenuBar.figure()
    it.button?.toolTip = "Belvin – neuer Auftrag: ⌃⌥J"
    let menu = NSMenu()
    func add(_ title: String, _ id: String) {
      let m = NSMenuItem(title: title, action: #selector(run(_:)), keyEquivalent: "")
      m.target = self
      m.representedObject = id
      menu.addItem(m)
    }
    add("Neuer Auftrag  ⌃⌥J", "ask")
    add("Gespräch starten", "conversation")
    menu.addItem(NSMenuItem.separator())
    add("Belvin zeigen", "show")
    it.menu = menu
    item = it
    registerHotKey()
  }

  @objc func run(_ sender: NSMenuItem) {
    fire(sender.representedObject as? String ?? "show")
  }

  func fire(_ id: String) {
    NSApp.activate(ignoringOtherApps: true)
    NSApp.windows.first?.makeKeyAndOrderFront(nil)
    if id != "show" { JunelsDevice.launch(id) }
  }

  /// Die Figur als einfarbiges Symbol (passt sich heller und dunkler Menüleiste an).
  static func figure() -> NSImage {
    let img = NSImage(size: NSSize(width: 18, height: 18), flipped: true) { _ in
      let s: CGFloat = 18.0 / 60.0
      NSColor.black.setFill()
      NSColor.black.setStroke()
      NSBezierPath(roundedRect: NSRect(x: 9 * s, y: 19 * s, width: 42 * s, height: 36 * s), xRadius: 15 * s, yRadius: 15 * s).fill()
      NSBezierPath(ovalIn: NSRect(x: 37.5 * s, y: 3.5 * s, width: 9 * s, height: 9 * s)).fill()
      let hook = NSBezierPath()
      hook.lineWidth = 6 * s
      hook.lineCapStyle = .round
      hook.move(to: NSPoint(x: 9 * s, y: 51 * s))
      hook.curve(to: NSPoint(x: 5 * s, y: 44 * s), controlPoint1: NSPoint(x: 5 * s, y: 50 * s), controlPoint2: NSPoint(x: 4 * s, y: 47 * s))
      hook.stroke()
      // Augen ausstanzen
      NSGraphicsContext.current?.compositingOperation = .destinationOut
      NSBezierPath(ovalIn: NSRect(x: 19.3 * s, y: 31 * s, width: 6.4 * s, height: 10 * s)).fill()
      NSBezierPath(ovalIn: NSRect(x: 34.3 * s, y: 31 * s, width: 6.4 * s, height: 10 * s)).fill()
      return true
    }
    img.isTemplate = true
    return img
  }

  /// Tastenkürzel ⌃⌥J, das überall gilt (auch wenn Belvin im Hintergrund ist).
  private func registerHotKey() {
    var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
    InstallEventHandler(GetApplicationEventTarget(), { _, _, _ in
      DispatchQueue.main.async { JunelsMenuBar.shared.fire("ask") }
      return noErr
    }, 1, &spec, nil, nil)
    var ref: EventHotKeyRef?
    let id = EventHotKeyID(signature: OSType(0x4A55_4E4C), id: 1)  // 'JUNL'
    RegisterEventHotKey(UInt32(kVK_ANSI_J), UInt32(controlKey | optionKey), id, GetApplicationEventTarget(), 0, &ref)
    hotKey = ref
  }
}

/// Einmal den ungefähren Standort holen (für das Wetter am Startbild).
final class JunelsLocator: NSObject, CLLocationManagerDelegate {
  static let shared = JunelsLocator()
  private let manager = CLLocationManager()
  private var waiting: [FlutterResult] = []
  private var timer: Timer?

  override init() {
    super.init()
    manager.delegate = self
    manager.desiredAccuracy = kCLLocationAccuracyKilometer
  }

  func get(ask: Bool, result: @escaping FlutterResult) {
    let st = CLLocationManager.authorizationStatus()
    if st == .denied || st == .restricted {
      result(FlutterError(code: "permission", message: "Standort ist für Belvin nicht erlaubt (Systemeinstellungen → Datenschutz → Ortungsdienste)", details: nil))
      return
    }
    if st == .notDetermined && !ask {
      result(FlutterError(code: "permission", message: "Standort ist für Belvin noch nicht erlaubt", details: nil))
      return
    }
    waiting.append(result)
    if waiting.count > 1 { return }
    manager.requestLocation()   // fragt beim ersten Mal nach der Erlaubnis
    timer = Timer.scheduledTimer(withTimeInterval: 25, repeats: false) { [weak self] _ in self?.finish(nil, "Kein Standort gefunden") }
  }

  private func finish(_ loc: CLLocation?, _ err: String?) {
    timer?.invalidate()
    timer = nil
    let all = waiting
    waiting = []
    for r in all {
      if let l = loc {
        r(["lat": l.coordinate.latitude, "lon": l.coordinate.longitude])
      } else {
        r(FlutterError(code: "location", message: err ?? "Standort nicht verfügbar", details: nil))
      }
    }
  }

  func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
    DispatchQueue.main.async { self.finish(locations.last, nil) }
  }

  func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
    // „noch unbekannt“ ist kein Fehler – weiter warten
    if let e = error as? CLError, e.code == .locationUnknown { return }
    DispatchQueue.main.async { self.finish(nil, "Standort nicht verfügbar – ist er für Belvin erlaubt? (Systemeinstellungen → Datenschutz → Ortungsdienste)") }
  }
}

// Kanal "junels/device" (Mac): E-Mail, WhatsApp, FaceTime-Anruf, Kalender (EventKit),
// Kontakte, freigegebene Ordner (Lesezeichen), Dateien suchen/umbenennen/verschieben,
// Dock-Menü und Dateien, die aufs Dock-Symbol gezogen werden.
enum JunelsDevice {
  static var channel: FlutterMethodChannel?
  static var quickActions: [(String, String)] = [("conversation", "Gespräch starten"), ("newchat", "Neuer Chat")]
  static var pendingOpen: [String] = []
  static var folders: [String: URL] = [:]   // Lesezeichen-ID → freigegebener Ordner
  static let events = EKEventStore()

  static func register(_ controller: FlutterViewController) {
    let ch = FlutterMethodChannel(name: "junels/device", binaryMessenger: controller.engine.binaryMessenger)
    channel = ch
    FlutterEventChannel(name: "junels/mic", binaryMessenger: controller.engine.binaryMessenger).setStreamHandler(JunelsVoiceIO.shared)
    startNetworkMonitor()
    JunelsMenuBar.shared.install()
    ch.setMethodCallHandler { call, result in
      let a = call.arguments as? [String: Any] ?? [:]
      switch call.method {
      case "networkStatus":
        result(networkOnline)
      // ---- Apps steuern (nur Apps aus der Freigabeliste; die Prüfung macht die App vorher)
      case "listApps":
        DispatchQueue.global(qos: .userInitiated).async {
          var out: [[String: String]] = []
          var seen = Set<String>()
          func add(_ url: URL) {
            guard let id = Bundle(url: url)?.bundleIdentifier, !seen.contains(id), id != Bundle.main.bundleIdentifier else { return }
            seen.insert(id)
            out.append(["name": url.deletingPathExtension().lastPathComponent, "id": id])
          }
          // In der Sandbox ist NSHomeDirectory() der Container – den echten Benutzerordner nehmen
          let home = getpwuid(getuid()).flatMap { String(validatingUTF8: $0.pointee.pw_dir) } ?? NSHomeDirectory()
          for dir in ["/Applications", "/Applications/Utilities", "/System/Applications", "/System/Applications/Utilities", home + "/Applications"] {
            let items = (try? FileManager.default.contentsOfDirectory(atPath: dir)) ?? []
            for name in items {
              let url = URL(fileURLWithPath: dir).appendingPathComponent(name)
              if name.hasSuffix(".app") { add(url); continue }
              // Unterordner wie /Applications/Adobe … eine Ebene tiefer
              var isDir: ObjCBool = false
              if FileManager.default.fileExists(atPath: url.path, isDirectory: &isDir), isDir.boolValue {
                for sub in ((try? FileManager.default.contentsOfDirectory(atPath: url.path)) ?? []) where sub.hasSuffix(".app") {
                  add(url.appendingPathComponent(sub))
                }
              }
            }
          }
          // Bekannte Apps über die Startdienste finden, egal wo sie liegen (z. B. Spotify)
          for id in ["com.spotify.client", "com.apple.Music", "com.apple.podcasts", "com.apple.TV", "com.apple.Safari",
                     "com.google.Chrome", "org.mozilla.firefox", "com.microsoft.edgemac", "com.tinyspeck.slackmacgap",
                     "com.microsoft.teams2", "us.zoom.xos", "com.hnc.Discord", "notion.id", "com.microsoft.VSCode",
                     "com.microsoft.Word", "com.microsoft.Excel", "com.microsoft.Powerpoint", "com.microsoft.Outlook",
                     "net.whatsapp.WhatsApp", "ru.keepcoder.Telegram", "org.whispersystems.signal-desktop"] where !seen.contains(id) {
            if let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: id) { add(url) }
          }
          out.sort { ($0["name"] ?? "").lowercased() < ($1["name"] ?? "").lowercased() }
          DispatchQueue.main.async { result(out) }
        }
      case "launchApp":
        guard let id = a["id"] as? String, let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: id) else {
          result(FlutterError(code: "app", message: "App nicht installiert", details: nil)); return
        }
        NSWorkspace.shared.openApplication(at: url, configuration: NSWorkspace.OpenConfiguration()) { _, err in
          DispatchQueue.main.async {
            if let err = err { result(FlutterError(code: "app", message: err.localizedDescription, details: nil)) } else { result(true) }
          }
        }
      case "mediaKey":
        // Musik-Apps per AppleScript (nur die im Entitlement erlaubten: Spotify, Musik, Podcasts, TV)
        let id = a["id"] as? String ?? "com.spotify.client"
        let verb: String
        switch a["key"] as? String ?? "playpause" {
        case "play": verb = "play"
        case "pause": verb = "pause"
        case "next": verb = "next track"
        case "previous": verb = "previous track"
        default: verb = "playpause"
        }
        let safeId = id.filter { $0.isLetter || $0.isNumber || $0 == "." || $0 == "-" }
        DispatchQueue.global(qos: .userInitiated).async {
          var err: NSDictionary?
          NSAppleScript(source: "tell application id \"\(safeId)\" to \(verb)")?.executeAndReturnError(&err)
          DispatchQueue.main.async {
            if let err = err {
              result(FlutterError(code: "app", message: (err[NSAppleScript.errorMessage] as? String) ?? "Steuern nicht erlaubt (Systemeinstellungen → Datenschutz → Automation)", details: nil))
            } else { result(true) }
          }
        }
      case "playSearch":
        // Spotify: Link (spotify:playlist:…) per AppleScript abspielen; ohne Link nur die Suche öffnen
        let id = a["id"] as? String ?? "com.spotify.client"
        let safeId = id.filter { $0.isLetter || $0.isNumber || $0 == "." || $0 == "-" }
        guard let uri = a["uri"] as? String, uri.range(of: "^spotify:[a-z]+:[A-Za-z0-9]+$", options: .regularExpression) != nil else {
          result(FlutterError(code: "app", message: "Kein abspielbarer Link gefunden", details: nil)); return
        }
        let running = !NSRunningApplication.runningApplications(withBundleIdentifier: id).isEmpty
        let playIt = {
          DispatchQueue.global(qos: .userInitiated).async {
            var err: NSDictionary?
            NSAppleScript(source: "tell application id \"\(safeId)\" to play track \"\(uri)\"")?.executeAndReturnError(&err)
            DispatchQueue.main.async {
              if let err = err {
                result(FlutterError(code: "app", message: (err[NSAppleScript.errorMessage] as? String) ?? "Steuern nicht erlaubt (Systemeinstellungen → Datenschutz → Automation)", details: nil))
              } else { result(true) }
            }
          }
        }
        if running {
          playIt()
        } else if let app = NSWorkspace.shared.urlForApplication(withBundleIdentifier: id) {
          NSWorkspace.shared.openApplication(at: app, configuration: NSWorkspace.OpenConfiguration()) { _, _ in
            DispatchQueue.main.asyncAfter(deadline: .now() + 4) { playIt() }
          }
        } else {
          result(FlutterError(code: "app", message: "App nicht installiert", details: nil))
        }
      case "openInApp":
        guard let s = a["url"] as? String, let u = URL(string: s) else { result(false); return }
        if let id = a["id"] as? String, let app = NSWorkspace.shared.urlForApplication(withBundleIdentifier: id) {
          // Läuft die App noch nicht, verliert z. B. Spotify den Link beim Kaltstart: erst starten, kurz warten, dann öffnen
          let running = !NSRunningApplication.runningApplications(withBundleIdentifier: id).isEmpty
          let openLink = {
            NSWorkspace.shared.open([u], withApplicationAt: app, configuration: NSWorkspace.OpenConfiguration()) { _, err in
              DispatchQueue.main.async {
                if let err = err { result(FlutterError(code: "app", message: err.localizedDescription, details: nil)) } else { result(true) }
              }
            }
          }
          if running {
            openLink()
          } else {
            NSWorkspace.shared.openApplication(at: app, configuration: NSWorkspace.OpenConfiguration()) { _, _ in
              DispatchQueue.main.asyncAfter(deadline: .now() + 4) { openLink() }
            }
          }
        } else {
          result(NSWorkspace.shared.open(u))
        }
      // Tresor: Geheimnisse im macOS-Schlüsselbund (nicht in den App-Dateien)
      case "vaultSet":
        let key = a["key"] as? String ?? ""
        let base: [String: Any] = [kSecClass as String: kSecClassGenericPassword,
                                   kSecAttrService as String: "io.junels.vault",
                                   kSecAttrAccount as String: key]
        SecItemDelete(base as CFDictionary)
        if let v = a["value"] as? String {
          var add = base
          add[kSecValueData as String] = Data(v.utf8)
          add[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlock
          let st = SecItemAdd(add as CFDictionary, nil)
          if st != errSecSuccess {
            result(FlutterError(code: "vault", message: "Schlüsselbund: Fehler \(st)", details: nil))
            return
          }
        }
        result(true)
      case "vaultGet":
        let q: [String: Any] = [kSecClass as String: kSecClassGenericPassword,
                                kSecAttrService as String: "io.junels.vault",
                                kSecAttrAccount as String: a["key"] as? String ?? "",
                                kSecReturnData as String: true,
                                kSecMatchLimit as String: kSecMatchLimitOne]
        var out: AnyObject?
        if SecItemCopyMatching(q as CFDictionary, &out) == errSecSuccess, let d = out as? Data {
          result(String(data: d, encoding: .utf8))
        } else {
          result(nil)
        }
      case "vaultKeys":
        let q: [String: Any] = [kSecClass as String: kSecClassGenericPassword,
                                kSecAttrService as String: "io.junels.vault",
                                kSecReturnAttributes as String: true,
                                kSecMatchLimit as String: kSecMatchLimitAll]
        var out: AnyObject?
        if SecItemCopyMatching(q as CFDictionary, &out) == errSecSuccess, let items = out as? [[String: Any]] {
          result(items.compactMap { $0[kSecAttrAccount as String] as? String })
        } else {
          result([String]())
        }
      case "takeLaunch":
        let files = pendingOpen
        pendingOpen = []
        let text = pendingText
        pendingText = nil
        var shared: Any = NSNull()
        if !files.isEmpty || text != nil {
          shared = ["text": text?.0 ?? "", "send": text?.1 ?? false,
                    "files": files.map { ["path": $0, "name": URL(fileURLWithPath: $0).lastPathComponent] }] as [String: Any]
        }
        let action = pendingAction
        pendingAction = nil
        let link = pendingLink
        pendingLink = nil
        result(["action": action ?? NSNull(), "shared": shared, "link": link ?? NSNull()] as [String: Any])
      case "composeEmail":
        var c = URLComponents()
        c.scheme = "mailto"
        c.path = a["to"] as? String ?? ""
        c.queryItems = [URLQueryItem(name: "subject", value: a["subject"] as? String ?? ""),
                        URLQueryItem(name: "body", value: a["body"] as? String ?? "")]
        result(c.url.map { NSWorkspace.shared.open($0) } ?? false)
      case "whatsapp":
        let phone = (a["phone"] as? String ?? "").filter { $0.isNumber }
        var c = URLComponents(string: "whatsapp://send")!
        c.queryItems = [URLQueryItem(name: "phone", value: phone), URLQueryItem(name: "text", value: a["text"] as? String ?? "")]
        if let u = c.url, NSWorkspace.shared.urlForApplication(toOpen: u) != nil {
          result(NSWorkspace.shared.open(u))
        } else {
          var w = URLComponents(string: "https://wa.me/\(phone)")!
          w.queryItems = [URLQueryItem(name: "text", value: a["text"] as? String ?? "")]
          result(w.url.map { NSWorkspace.shared.open($0) } ?? false)
        }
      case "dial":
        let n = (a["number"] as? String ?? "").filter { $0.isNumber || $0 == "+" }
        result(URL(string: "tel:\(n)").map { NSWorkspace.shared.open($0) } ?? false)
      case "calendarInsert":
        // .ics erzeugen und öffnen → Kalender fragt, in welchen Kalender
        let fmt = DateFormatter()
        fmt.dateFormat = "yyyyMMdd'T'HHmmss'Z'"
        fmt.timeZone = TimeZone(identifier: "UTC")
        let dayFmt = DateFormatter()
        dayFmt.dateFormat = "yyyyMMdd"
        let begin = Date(timeIntervalSince1970: ((a["begin"] as? NSNumber)?.doubleValue ?? 0) / 1000)
        let end = Date(timeIntervalSince1970: ((a["end"] as? NSNumber)?.doubleValue ?? 0) / 1000)
        let allDay = a["allDay"] as? Bool ?? false
        func esc(_ s: String) -> String {
          s.replacingOccurrences(of: "\\", with: "\\\\").replacingOccurrences(of: "\n", with: "\\n")
            .replacingOccurrences(of: ",", with: "\\,").replacingOccurrences(of: ";", with: "\\;")
        }
        var ics = "BEGIN:VCALENDAR\r\nVERSION:2.0\r\nPRODID:-//Junels//DE\r\nBEGIN:VEVENT\r\n"
        ics += "UID:\(UUID().uuidString)@junels\r\nDTSTAMP:\(fmt.string(from: Date()))\r\n"
        if allDay {
          ics += "DTSTART;VALUE=DATE:\(dayFmt.string(from: begin))\r\nDTEND;VALUE=DATE:\(dayFmt.string(from: end))\r\n"
        } else {
          ics += "DTSTART:\(fmt.string(from: begin))\r\nDTEND:\(fmt.string(from: end))\r\n"
        }
        ics += "SUMMARY:\(esc(a["title"] as? String ?? "Termin"))\r\n"
        if let l = a["location"] as? String, !l.isEmpty { ics += "LOCATION:\(esc(l))\r\n" }
        if let n = a["notes"] as? String, !n.isEmpty { ics += "DESCRIPTION:\(esc(n))\r\n" }
        ics += "END:VEVENT\r\nEND:VCALENDAR\r\n"
        let f = FileManager.default.temporaryDirectory.appendingPathComponent("Termin-\(Int(Date().timeIntervalSince1970)).ics")
        do {
          try ics.write(to: f, atomically: true, encoding: .utf8)
          result(NSWorkspace.shared.open(f))
        } catch {
          result(FlutterError(code: "calendar", message: error.localizedDescription, details: nil))
        }
      // Ungefährer Standort fürs Wetter. ask=false: nur, wenn schon erlaubt (fragt nie von selbst).
      case "location":
        JunelsLocator.shared.get(ask: (a["ask"] as? Bool) ?? false, result: result)
      case "calendarList":
        let from = Date(timeIntervalSince1970: ((a["from"] as? NSNumber)?.doubleValue ?? 0) / 1000)
        let to = Date(timeIntervalSince1970: ((a["to"] as? NSNumber)?.doubleValue ?? 0) / 1000)
        let done: (Bool, Error?) -> Void = { ok, err in
          DispatchQueue.main.async {
            guard ok else {
              result(FlutterError(code: "permission", message: err?.localizedDescription ?? "Kein Zugriff auf den Kalender – in den Systemeinstellungen erlauben", details: nil))
              return
            }
            let pred = events.predicateForEvents(withStart: from, end: to, calendars: nil)
            let list = events.events(matching: pred).sorted { $0.startDate < $1.startDate }.prefix(100).map { e -> [String: Any] in
              ["title": e.title ?? "", "begin": Int(e.startDate.timeIntervalSince1970 * 1000),
               "end": Int(e.endDate.timeIntervalSince1970 * 1000), "allDay": e.isAllDay,
               "location": e.location ?? "", "calendar": e.calendar?.title ?? "",
               "notes": (e.notes ?? "") + ((e.attendees ?? []).map { "\nTeilnehmer: " + $0.url.absoluteString.replacingOccurrences(of: "mailto:", with: "") }.joined())]
            }
            result(Array(list))
          }
        }
        if #available(macOS 14.0, *) {
          events.requestFullAccessToEvents(completion: done)
        } else {
          events.requestAccess(to: .event, completion: done)
        }
      case "calendarChange":
        // Termin über Titel + Beginn finden, dann verschieben oder löschen (nur dieses Vorkommen)
        let title = (a["title"] as? String ?? "").lowercased()
        let begin = Date(timeIntervalSince1970: ((a["begin"] as? NSNumber)?.doubleValue ?? 0) / 1000)
        let del = a["delete"] as? Bool ?? false
        let nb = (a["newBegin"] as? NSNumber).map { Date(timeIntervalSince1970: $0.doubleValue / 1000) }
        let ne = (a["newEnd"] as? NSNumber).map { Date(timeIntervalSince1970: $0.doubleValue / 1000) }
        let change: (Bool, Error?) -> Void = { ok, err in
          DispatchQueue.main.async {
            guard ok else {
              result(FlutterError(code: "permission", message: err?.localizedDescription ?? "Kein Zugriff auf den Kalender – in den Systemeinstellungen erlauben", details: nil))
              return
            }
            let pred = events.predicateForEvents(withStart: begin.addingTimeInterval(-120), end: begin.addingTimeInterval(120), calendars: nil)
            let hit = events.events(matching: pred).first {
              ($0.title ?? "").lowercased() == title && abs($0.startDate.timeIntervalSince(begin)) < 90 && $0.calendar.allowsContentModifications
            }
            guard let e = hit else { return result(false) }
            do {
              if del {
                try events.remove(e, span: .thisEvent, commit: true)
              } else {
                if let nb = nb { e.startDate = nb }
                if let ne = ne { e.endDate = ne }
                try events.save(e, span: .thisEvent, commit: true)
              }
              result(true)
            } catch {
              result(FlutterError(code: "calendar", message: error.localizedDescription, details: nil))
            }
          }
        }
        if #available(macOS 14.0, *) {
          events.requestFullAccessToEvents(completion: change)
        } else {
          events.requestAccess(to: .event, completion: change)
        }
      case "contacts":
        let q = a["query"] as? String ?? ""
        let store = CNContactStore()
        store.requestAccess(for: .contacts) { ok, err in
          guard ok else {
            DispatchQueue.main.async {
              result(FlutterError(code: "permission", message: err?.localizedDescription ?? "Kein Zugriff auf Kontakte – in den Systemeinstellungen erlauben", details: nil))
            }
            return
          }
          let keys = [CNContactGivenNameKey, CNContactFamilyNameKey, CNContactOrganizationNameKey,
                      CNContactPhoneNumbersKey, CNContactEmailAddressesKey] as [CNKeyDescriptor]
          let found = (try? store.unifiedContacts(matching: CNContact.predicateForContacts(matchingName: q), keysToFetch: keys)) ?? []
          let list = found.prefix(10).map { c -> [String: Any] in
            let name = [c.givenName, c.familyName].filter { !$0.isEmpty }.joined(separator: " ")
            return ["name": name.isEmpty ? c.organizationName : name,
                    "phones": c.phoneNumbers.map { $0.value.stringValue },
                    "emails": c.emailAddresses.map { $0.value as String }]
          }
          DispatchQueue.main.async { result(Array(list)) }
        }
      case "pickFolder":
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.allowsMultipleSelection = false
        panel.prompt = "Freigeben"
        panel.message = a["message"] as? String ?? "Ordner für Belvin freigeben"
        guard panel.runModal() == .OK, let url = panel.url else { return result(NSNull()) }
        do {
          let data = try url.bookmarkData(options: .withSecurityScope, includingResourceValuesForKeys: nil, relativeTo: nil)
          let id = data.base64EncodedString()
          _ = url.startAccessingSecurityScopedResource()
          folders[id] = url
          result(["id": id, "name": url.lastPathComponent, "path": url.path])
        } catch {
          result(FlutterError(code: "folder", message: error.localizedDescription, details: nil))
        }
      case "grantFolders":
        // gespeicherte Freigaben beim Start wieder öffnen
        var ok: [[String: String]] = []
        for id in a["ids"] as? [String] ?? [] {
          guard folders[id] == nil, let data = Data(base64Encoded: id) else {
            if let u = folders[id] { ok.append(["id": id, "path": u.path]) }
            continue
          }
          var stale = false
          if let u = try? URL(resolvingBookmarkData: data, options: .withSecurityScope, relativeTo: nil, bookmarkDataIsStale: &stale) {
            _ = u.startAccessingSecurityScopedResource()
            folders[id] = u
            ok.append(["id": id, "path": u.path])
          }
        }
        result(ok)
      case "scanFolder":
        guard let root = folders[a["id"] as? String ?? ""] else { return result(FlutterError(code: "folder", message: "Ordner nicht freigegeben", details: nil)) }
        let since = Date(timeIntervalSince1970: ((a["since"] as? NSNumber)?.doubleValue ?? 0) / 1000)
        let max = (a["max"] as? NSNumber)?.intValue ?? 30
        let dirs = a["dirs"] as? Bool ?? false
        DispatchQueue.global(qos: .utility).async {
          var out: [[String: Any]] = []
          let keys: [URLResourceKey] = [.contentModificationDateKey, .isRegularFileKey, .isDirectoryKey]
          let rootPath = root.standardizedFileURL.path
          if let en = FileManager.default.enumerator(at: root, includingPropertiesForKeys: keys, options: [.skipsHiddenFiles, .skipsPackageDescendants]) {
            for case let u as URL in en {
              if out.count >= max { break }
              if en.level > 3 { en.skipDescendants(); continue }
              let v = try? u.resourceValues(forKeys: Set(keys))
              if v?.isDirectory == true {
                // Unterordner der ersten Ebene = Projekte (fürs Wissensnetz)
                if dirs && en.level == 1 { out.append(["dir": true, "name": u.lastPathComponent, "rel": ""]) }
                if ["node_modules", "vendor", "build", "dist", ".git", "Pods"].contains(u.lastPathComponent) { en.skipDescendants() }
                continue
              }
              let ext = u.pathExtension.lowercased()
              guard ["pdf", "txt", "md"].contains(ext) else { continue }
              guard v?.isRegularFile == true, let m = v?.contentModificationDate, m > since else { continue }
              var rel = u.deletingLastPathComponent().standardizedFileURL.path
              rel = rel.hasPrefix(rootPath) ? String(rel.dropFirst(rootPath.count)) : ""
              rel = rel.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
              out.append(["path": u.path, "name": u.lastPathComponent, "modified": Int(m.timeIntervalSince1970 * 1000), "rel": rel])
            }
          }
          DispatchQueue.main.async { result(out) }
        }
      case "fileSearch":
        let q = (a["query"] as? String ?? "").lowercased()
        let words = q.split(separator: " ").map(String.init).filter { !$0.isEmpty }
        let ext = (a["ext"] as? String ?? "").lowercased().replacingOccurrences(of: ".", with: "")
        DispatchQueue.global(qos: .userInitiated).async {
          var out: [[String: Any]] = []
          let keys: [URLResourceKey] = [.contentModificationDateKey, .fileSizeKey, .isDirectoryKey]
          for root in folders.values {
            guard let en = FileManager.default.enumerator(at: root, includingPropertiesForKeys: keys, options: [.skipsHiddenFiles, .skipsPackageDescendants]) else { continue }
            var seen = 0
            for case let u as URL in en {
              seen += 1
              if seen > 20000 || out.count >= 40 { break }
              let name = u.lastPathComponent.lowercased()
              if !ext.isEmpty && u.pathExtension.lowercased() != ext { continue }
              if !words.allSatisfy({ name.contains($0) }) { continue }
              let v = try? u.resourceValues(forKeys: Set(keys))
              out.append(["path": u.path, "name": u.lastPathComponent, "dir": v?.isDirectory ?? false,
                          "size": v?.fileSize ?? 0, "modified": Int((v?.contentModificationDate ?? Date()).timeIntervalSince1970 * 1000)])
            }
          }
          DispatchQueue.main.async { result(out) }
        }
      case "fileRename", "fileMove", "fileMkdir":
        let src = URL(fileURLWithPath: a["path"] as? String ?? "")
        func inside(_ u: URL) -> Bool {
          let p = u.standardizedFileURL.path
          return folders.values.contains { p == $0.standardizedFileURL.path || p.hasPrefix($0.standardizedFileURL.path + "/") }
        }
        do {
          switch call.method {
          case "fileRename":
            let name = (a["name"] as? String ?? "").replacingOccurrences(of: "/", with: "-")
            let dst = src.deletingLastPathComponent().appendingPathComponent(name)
            guard inside(src), inside(dst), !name.isEmpty else { throw NSError(domain: "junels", code: 1, userInfo: [NSLocalizedDescriptionKey: "Nur in freigegebenen Ordnern erlaubt"]) }
            if FileManager.default.fileExists(atPath: dst.path) { throw NSError(domain: "junels", code: 2, userInfo: [NSLocalizedDescriptionKey: "\(name) gibt es dort schon"]) }
            try FileManager.default.moveItem(at: src, to: dst)
            result(dst.path)
          case "fileMove":
            let dir = URL(fileURLWithPath: a["folder"] as? String ?? "")
            let dst = dir.appendingPathComponent(src.lastPathComponent)
            guard inside(src), inside(dir) else { throw NSError(domain: "junels", code: 1, userInfo: [NSLocalizedDescriptionKey: "Nur in freigegebenen Ordnern erlaubt"]) }
            if FileManager.default.fileExists(atPath: dst.path) { throw NSError(domain: "junels", code: 2, userInfo: [NSLocalizedDescriptionKey: "\(src.lastPathComponent) gibt es im Zielordner schon"]) }
            try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
            try FileManager.default.moveItem(at: src, to: dst)
            result(dst.path)
          default:
            guard inside(src) else { throw NSError(domain: "junels", code: 1, userInfo: [NSLocalizedDescriptionKey: "Nur in freigegebenen Ordnern erlaubt"]) }
            try FileManager.default.createDirectory(at: src, withIntermediateDirectories: true)
            result(src.path)
          }
        } catch {
          result(FlutterError(code: "file", message: error.localizedDescription, details: nil))
        }
      // ---- Sprachausgabe: ein fertiger Satz (WAV) – AVAudioPlayer startet sofort und meldet das Ende zuverlässig
      case "playClip":
        guard let path = a["path"] as? String else { result(false); return }
        // Läuft die Sprachverarbeitung (Gespräch), über dieselbe Audio-Engine spielen – nur dann kennt die
        // Echo-Unterdrückung den Ton und zieht ihn aus dem Mikrofon heraus
        if JunelsVoiceIO.shared.running { JunelsVoiceIO.shared.play(path, result) } else { JunelsAudio.play(path, result) }
      case "talkPcm":
        // Laufender Ton eines Modells, das gleichzeitig hört und spricht (24 kHz mono)
        if let d = (a["pcm"] as? FlutterStandardTypedData)?.data { JunelsVoiceIO.shared.talk(d) }
        result(nil)
      case "talkStop":
        JunelsVoiceIO.shared.talkStop()
        result(nil)
      case "clipVolume":
        // Sofort leiser, wenn jemand hineinredet (und wieder lauter)
        let v = Float(a["volume"] as? Double ?? 1)
        JunelsVoiceIO.shared.setVolume(v)
        JunelsAudio.shared.setVolume(v)
        result(true)
      case "stopClip":
        JunelsVoiceIO.shared.stopPlay()
        JunelsAudio.stop()
        result(true)
      // ---- Mikrofon mit Apples Sprachverarbeitung (Echo-Unterdrückung wie bei FaceTime)
      // ---- Privater Chat: Touch ID oder Mac-Passwort
      case "authenticate":
        let ctx = LAContext()
        var err: NSError?
        guard ctx.canEvaluatePolicy(.deviceOwnerAuthentication, error: &err) else {
          result("nolock")
          return
        }
        ctx.evaluatePolicy(.deviceOwnerAuthentication, localizedReason: a["reason"] as? String ?? "Privaten Chat öffnen") { ok, _ in
          DispatchQueue.main.async { result(ok ? "ok" : "cancel") }
        }
      // ---- Computer bedienen: Belvin Helfer (ohne Sandbox) starten bzw. beenden
      case "helperReveal":
        NSWorkspace.shared.activateFileViewerSelecting([Bundle.main.bundleURL.appendingPathComponent("Contents/Helpers/Junels Helfer.app")])
        result(true)
      case "helperStart", "helperQuit":
        let helper = Bundle.main.bundleURL.appendingPathComponent("Contents/Helpers/Junels Helfer.app")
        guard FileManager.default.fileExists(atPath: helper.path) else { result(FlutterError(code: "helper", message: "Belvin Helfer fehlt in dieser Version", details: nil)); return }
        var c = URLComponents()
        c.scheme = "junels-helfer"
        c.host = call.method == "helperQuit" ? "quit" : "start"
        c.queryItems = [
          URLQueryItem(name: "port", value: "\(a["port"] as? Int ?? 0)"),
          URLQueryItem(name: "token", value: a["token"] as? String ?? ""),
          URLQueryItem(name: "parent", value: "\(ProcessInfo.processInfo.processIdentifier)"),
        ]
        let cfg = NSWorkspace.OpenConfiguration()
        cfg.activates = false
        cfg.addsToRecentItems = false
        NSWorkspace.shared.open([c.url!], withApplicationAt: helper, configuration: cfg) { _, err in
          DispatchQueue.main.async {
            if let e = err { result(FlutterError(code: "helper", message: e.localizedDescription, details: nil)) } else { result(true) }
          }
        }
      case "voiceStart":
        do {
          try JunelsVoiceIO.shared.start()
          result(true)
        } catch {
          JunelsVoiceIO.shared.stop()
          result(FlutterError(code: "voice", message: error.localizedDescription, details: nil))
        }
      case "voiceStop":
        JunelsVoiceIO.shared.stop()
        result(true)
      case "setQuickActions":
        let items = a["items"] as? [[String: String]] ?? []
        quickActions = items.map { ($0["id"] ?? "", $0["label"] ?? "") }
        result(true)
      case "pinQuickAction":
        result(false)
      case "scanCode":
        JunelsScanner.shared.start(result)
      case "spellCheck":
        // Tippfehler finden (Systemwörterbuch, Deutsch/Englisch je nach Text) – nur lokal, nichts verlässt den Mac
        let text = a["text"] as? String ?? ""
        let lang = a["lang"] as? String ?? "de"
        let checker = NSSpellChecker.shared
        let ns = text as NSString
        var out: [[String: Any]] = []
        var start = 0
        let tag = NSSpellChecker.uniqueSpellDocumentTag()
        while start < ns.length && out.count < 20 {
          var count = 0
          let r = checker.checkSpelling(of: text, startingAt: start, language: lang, wrap: false, inSpellDocumentWithTag: tag, wordCount: &count)
          if r.location == NSNotFound || r.length == 0 { break }
          let word = ns.substring(with: r)
          let guesses = checker.guesses(forWordRange: r, in: text, language: lang, inSpellDocumentWithTag: tag) ?? []
          let corr = checker.correction(forWordRange: r, in: text, language: lang, inSpellDocumentWithTag: tag)
          out.append(["start": r.location, "end": r.location + r.length, "word": word, "fix": corr ?? (guesses.first ?? ""), "guesses": Array(guesses.prefix(4))])
          start = r.location + r.length
        }
        NSSpellChecker.shared.closeSpellDocument(withTag: tag)
        result(out)
      case "decodeImage":
        let path = a["path"] as? String ?? ""
        DispatchQueue.global(qos: .userInitiated).async {
          let codes = JunelsScanner.decode(path)
          DispatchQueue.main.async { result(codes) }
        }
      default:
        result(FlutterMethodNotImplemented)
      }
    }
  }

  // Dock-Menü (Rechtsklick aufs Dock-Symbol)
  // Netzwerkstatus des Systems (online/offline) – Belvin sendet dafür selbst nichts
  static var networkOnline = true
  static var netMonitor: NWPathMonitor?
  static func startNetworkMonitor() {
    guard netMonitor == nil else { return }
    let m = NWPathMonitor()
    m.pathUpdateHandler = { path in
      let online = path.status == .satisfied
      DispatchQueue.main.async {
        if online != networkOnline {
          networkOnline = online
          channel?.invokeMethod("network", arguments: ["online": online])
        }
      }
    }
    m.start(queue: DispatchQueue(label: "junels.net"))
    netMonitor = m
  }

  static func dockMenu() -> NSMenu {
    let menu = NSMenu()
    for (id, label) in quickActions {
      let item = NSMenuItem(title: label, action: #selector(DockTarget.run(_:)), keyEquivalent: "")
      item.target = DockTarget.shared
      item.representedObject = id
      menu.addItem(item)
    }
    return menu
  }

  static func launch(_ id: String) {
    NSApp.activate(ignoringOtherApps: true)
    if let ch = channel { ch.invokeMethod("launchAction", arguments: ["id": id]) } else { pendingAction = id }
  }

  static var pendingLink: String?

  /// junels://sso/… usw. an die App (nicht in den Chat).
  static func link(_ url: String) {
    NSApp.activate(ignoringOtherApps: true)
    if let ch = channel { ch.invokeMethod("link", arguments: ["url": url]) } else { pendingLink = url }
  }

  static var pendingText: (String, Bool)?
  static var pendingAction: String?

  /// Text aus dem Dienste-Menü oder einem junels://-Link an den Agenten geben.
  static func shareText(_ text: String, send: Bool = false) {
    let t = text.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !t.isEmpty else { return }
    NSApp.activate(ignoringOtherApps: true)
    if let ch = channel {
      ch.invokeMethod("shared", arguments: ["text": t, "send": send, "files": [Any]()])
    } else {
      pendingText = (t, send)
    }
  }

  /// Dateien, die aufs Dock-Symbol gezogen oder mit „Öffnen mit“ an Belvin gegeben wurden.
  static func open(_ paths: [String]) {
    guard !paths.isEmpty else { return }
    NSApp.activate(ignoringOtherApps: true)
    if let ch = channel {
      ch.invokeMethod("shared", arguments: ["text": "", "files": paths.map { ["path": $0, "name": URL(fileURLWithPath: $0).lastPathComponent] }])
    } else {
      pendingOpen.append(contentsOf: paths)
    }
  }
}

final class DockTarget: NSObject {
  static let shared = DockTarget()
  @objc func run(_ sender: NSMenuItem) {
    if let id = sender.representedObject as? String { JunelsDevice.launch(id) }
  }
  @objc func openDocuments(_ event: NSAppleEventDescriptor, withReplyEvent reply: NSAppleEventDescriptor) {
    guard let list = event.paramDescriptor(forKeyword: AEKeyword(0x2D2D_2D2D)) else { return }  // '----'
    var paths: [String] = []
    if list.numberOfItems == 0 {
      if let u = list.fileURLValue { paths.append(u.path) }
    } else {
      for i in 1...list.numberOfItems {
        if let u = list.atIndex(i)?.fileURLValue { paths.append(u.path) }
      }
    }
    JunelsDevice.open(paths)
  }
}


/// Dienste-Menü („An Belvin senden“) und Links junels://frage?text=… (z. B. aus der Kurzbefehle-App).
final class JunelsServices: NSObject {
  static let shared = JunelsServices()

  @objc func sendToJunels(_ pboard: NSPasteboard, userData: String?, error: AutoreleasingUnsafeMutablePointer<NSString?>) {
    var text = pboard.string(forType: .string) ?? ""
    if text.isEmpty, let u = pboard.string(forType: .URL) { text = u }
    if text.isEmpty, let urls = pboard.readObjects(forClasses: [NSURL.self]) as? [URL] {
      let files = urls.filter { $0.isFileURL }.map { $0.path }
      if !files.isEmpty {
        JunelsDevice.open(files)
        return
      }
      text = urls.map { $0.absoluteString }.joined(separator: "\n")
    }
    JunelsDevice.shareText(text)
  }

  @objc func handleURL(_ event: NSAppleEventDescriptor, withReplyEvent reply: NSAppleEventDescriptor) {
    guard let s = event.paramDescriptor(forKeyword: AEKeyword(0x2D2D_2D2D))?.stringValue,
          let u = URLComponents(string: s) else { return }
    let q = u.queryItems?.first(where: { ["text", "q", "frage"].contains($0.name) })?.value ?? ""
    switch (u.host ?? "").lowercased() {
    case "sso":
      JunelsDevice.link(s)
    case "neu", "newchat", "chat":
      JunelsDevice.launch("newchat")
      if !q.isEmpty { JunelsDevice.shareText(q) }
    case "sprechen", "gespraech", "gespräch", "voice":
      JunelsDevice.launch("conversation")
    case "einfuegen", "text":
      JunelsDevice.shareText(q)
    default:  // frage, ask
      if q.isEmpty { JunelsDevice.launch("newchat") } else { JunelsDevice.shareText(q, send: true) }
    }
  }
}

/// Wiedergabe der Sätze am Mac (statt AVPlayer, der beim gleichzeitigen Aufnehmen hängen blieb).
final class JunelsAudio: NSObject, AVAudioPlayerDelegate {
  static let shared = JunelsAudio()
  var player: AVAudioPlayer?
  var pending: FlutterResult?
  private var volume: Float = 1

  func setVolume(_ v: Float) {
    volume = v
    player?.setVolume(v, fadeDuration: 0.04)
  }

  static func play(_ path: String, _ result: @escaping FlutterResult) {
    shared.finish(false)
    do {
      let p = try AVAudioPlayer(contentsOf: URL(fileURLWithPath: path))
      p.delegate = shared
      p.volume = shared.volume
      shared.player = p
      shared.pending = result
      p.prepareToPlay()
      if !p.play() { shared.finish(false) }
    } catch {
      result(FlutterError(code: "audio", message: error.localizedDescription, details: nil))
    }
  }

  static func stop() {
    shared.player?.stop()
    shared.finish(false)
  }

  func finish(_ ok: Bool) {
    let r = pending
    pending = nil
    player = nil
    r?(ok)
  }

  func audioPlayerDidFinishPlaying(_ p: AVAudioPlayer, successfully flag: Bool) {
    if p === player { finish(flag) }
  }

  func audioPlayerDecodeErrorDidOccur(_ p: AVAudioPlayer, error: Error?) {
    if p === player { finish(false) }
  }
}

/// Aufnahme und Wiedergabe in EINER Audio-Engine mit eingeschalteter Sprachverarbeitung:
/// macOS kennt so den abgespielten Ton und entfernt ihn aus dem Mikrofon (Echo-Unterdrückung).
/// Mikrofon-Blöcke gehen als 16-kHz-Mono-Float an Dart (EventChannel „junels/mic“).
final class JunelsVoiceIO: NSObject, FlutterStreamHandler {
  static let shared = JunelsVoiceIO()
  private var engine = AVAudioEngine()
  private var player = AVAudioPlayerNode()
  private var talker = AVAudioPlayerNode()
  private let talkFormat = AVAudioFormat(commonFormat: .pcmFormatFloat32, sampleRate: 24000, channels: 1, interleaved: false)!
  private var talkQueued = 0
  private var talkRound = 0
  private var attached = false
  private var sink: FlutterEventSink?
  private var converter: AVAudioConverter?
  private(set) var running = false
  private var pending: FlutterResult?
  private var token = 0
  private let outFormat = AVAudioFormat(commonFormat: .pcmFormatFloat32, sampleRate: 16000, channels: 1, interleaved: false)!

  func onListen(withArguments arguments: Any?, eventSink events: @escaping FlutterEventSink) -> FlutterError? {
    sink = events
    return nil
  }

  func onCancel(withArguments arguments: Any?) -> FlutterError? {
    sink = nil
    return nil
  }

  /// Fehler -10875 (Initialisierung) kommt vor, wenn ein Rest der letzten Sitzung noch hängt oder das
  /// Ausgabegerät gerade wechselt: einmal sauber neu aufsetzen und kurz warten, dann erneut versuchen.
  func start() throws {
    if running { return }
    do {
      try startOnce()
    } catch {
      teardown()
      Thread.sleep(forTimeInterval: 0.35)
      try startOnce()
    }
  }

  private func teardown() {
    if attached || running {
      engine.inputNode.removeTap(onBus: 0)
      engine.stop()
      try? engine.inputNode.setVoiceProcessingEnabled(false)
    }
    engine.reset()
    attached = false
    running = false
  }

  private func startOnce() throws {
    engine = AVAudioEngine()
    player = AVAudioPlayerNode() // ein Knoten gehört genau zu einer Engine – nie den alten weiterverwenden
    attached = false
    let input = engine.inputNode
    _ = engine.outputNode // Ausgabe zuerst anlegen: Sprachverarbeitung braucht beide Seiten
    try input.setVoiceProcessingEnabled(true)
    if #available(macOS 14.0, *) {
      // andere Programme nicht leiser drehen
      input.voiceProcessingOtherAudioDuckingConfiguration =
        AVAudioVoiceProcessingOtherAudioDuckingConfiguration(enableAdvancedDucking: false, duckingLevel: .min)
    }
    engine.attach(player)
    talker = AVAudioPlayerNode()
    engine.attach(talker)
    attached = true
    engine.connect(talker, to: engine.mainMixerNode, format: talkFormat)
    engine.connect(player, to: engine.mainMixerNode, format: nil)
    let inFormat = input.outputFormat(forBus: 0)
    guard inFormat.sampleRate > 0, let conv = AVAudioConverter(from: inFormat, to: outFormat) else {
      throw NSError(domain: "junels", code: 1, userInfo: [NSLocalizedDescriptionKey: "Mikrofonformat nicht nutzbar (\(inFormat))"])
    }
    conv.downmix = true
    converter = conv
    input.installTap(onBus: 0, bufferSize: 2048, format: inFormat) { [weak self] buf, _ in
      self?.forward(buf)
    }
    engine.prepare()
    try engine.start()
    running = true
  }

  func stop() {
    stopPlay()
    talkStop()
    if attached || running {
      engine.inputNode.removeTap(onBus: 0)
      engine.stop()
      try? engine.inputNode.setVoiceProcessingEnabled(false)
    }
    running = false
    converter = nil
  }

  private func forward(_ buf: AVAudioPCMBuffer) {
    guard let conv = converter, sink != nil else { return }
    let cap = AVAudioFrameCount(Double(buf.frameLength) * 16000.0 / buf.format.sampleRate + 64)
    guard let out = AVAudioPCMBuffer(pcmFormat: outFormat, frameCapacity: cap) else { return }
    var fed = false
    var err: NSError?
    conv.convert(to: out, error: &err) { _, status in
      if fed {
        status.pointee = .noDataNow
        return nil
      }
      fed = true
      status.pointee = .haveData
      return buf
    }
    guard err == nil, out.frameLength > 0, let ch = out.floatChannelData else { return }
    let data = Data(bytes: ch[0], count: Int(out.frameLength) * MemoryLayout<Float>.size)
    DispatchQueue.main.async { [weak self] in
      self?.sink?(FlutterStandardTypedData(float32: data))
    }
  }

  func play(_ path: String, _ result: @escaping FlutterResult) {
    stopPlay()
    do {
      let file = try AVAudioFile(forReading: URL(fileURLWithPath: path))
      engine.disconnectNodeOutput(player)
      engine.connect(player, to: engine.mainMixerNode, format: file.processingFormat)
      token += 1
      let my = token
      pending = result
      player.scheduleFile(file, at: nil, completionCallbackType: .dataPlayedBack) { [weak self] _ in
        DispatchQueue.main.async {
          guard let self = self, self.token == my else { return }
          self.finish(true)
        }
      }
      if !engine.isRunning { try engine.start() }
      player.volume = volume
      player.play()
    } catch {
      pending = nil
      result(FlutterError(code: "audio", message: error.localizedDescription, details: nil))
    }
  }

  private var volume: Float = 1
  func setVolume(_ v: Float) {
    volume = v
    if attached { player.volume = v }
  }

  /// Ein Stück laufenden Ton anhängen. Beginnt eine Rede neu, kommt ein kurzer Vorlauf davor, damit es nicht stottert.
  func talk(_ data: Data) {
    guard running, attached else { return }
    let n = data.count / MemoryLayout<Float>.size
    let lead = talkQueued == 0 ? 1920 : 0 // 80 ms
    guard n > 0, let buf = AVAudioPCMBuffer(pcmFormat: talkFormat, frameCapacity: AVAudioFrameCount(n + lead)), let ch = buf.floatChannelData else { return }
    buf.frameLength = AVAudioFrameCount(n + lead)
    for i in 0..<lead { ch[0][i] = 0 }
    data.withUnsafeBytes { raw in
      if let p = raw.bindMemory(to: Float.self).baseAddress { (ch[0] + lead).update(from: p, count: n) }
    }
    talkQueued += 1
    let round = talkRound
    talker.scheduleBuffer(buf, completionCallbackType: .dataPlayedBack) { [weak self] _ in
      DispatchQueue.main.async {
        guard let self = self, self.talkRound == round else { return }
        self.talkQueued -= 1
      }
    }
    if !talker.isPlaying { talker.play() }
  }

  func talkStop() {
    talkRound += 1
    talkQueued = 0
    if attached { talker.stop() }
  }

  func stopPlay() {
    token += 1
    if attached { player.stop() }
    finish(false)
  }

  private func finish(_ ok: Bool) {
    let r = pending
    pending = nil
    r?(ok)
  }
}


/// Code-Scanner am Mac: kleines Fenster mit dem Kamerabild; Vision erkennt Barcodes und QR-Codes.
/// Sobald ein Code gelesen ist, schließt das Fenster von selbst. Schließen = abbrechen.
final class JunelsScanner: NSObject, AVCaptureVideoDataOutputSampleBufferDelegate, NSWindowDelegate {
  static let shared = JunelsScanner()
  private var session: AVCaptureSession?
  private var panel: NSPanel?
  private var done: FlutterResult?
  private var last = Date.distantPast
  private let queue = DispatchQueue(label: "junels.scanner")

  func start(_ result: @escaping FlutterResult) {
    if done != nil {
      panel?.makeKeyAndOrderFront(nil)
      result(FlutterError(code: "scan", message: "Der Scanner ist schon offen.", details: nil))
      return
    }
    switch AVCaptureDevice.authorizationStatus(for: .video) {
    case .authorized:
      open(result)
    case .notDetermined:
      AVCaptureDevice.requestAccess(for: .video) { ok in
        DispatchQueue.main.async {
          if ok { self.open(result) } else { result(FlutterError(code: "scan", message: "Kein Zugriff auf die Kamera.", details: nil)) }
        }
      }
    default:
      result(FlutterError(code: "scan", message: "Kamera nicht freigegeben: Systemeinstellungen → Datenschutz & Sicherheit → Kamera → Belvin.", details: nil))
    }
  }

  private func open(_ result: @escaping FlutterResult) {
    guard let dev = AVCaptureDevice.default(for: .video), let input = try? AVCaptureDeviceInput(device: dev) else {
      result(FlutterError(code: "scan", message: "Keine Kamera gefunden.", details: nil))
      return
    }
    let s = AVCaptureSession()
    s.sessionPreset = .high
    guard s.canAddInput(input) else {
      result(FlutterError(code: "scan", message: "Die Kamera ist gerade belegt.", details: nil))
      return
    }
    s.addInput(input)
    let out = AVCaptureVideoDataOutput()
    out.alwaysDiscardsLateVideoFrames = true
    out.setSampleBufferDelegate(self, queue: queue)
    if s.canAddOutput(out) { s.addOutput(out) }

    let p = NSPanel(contentRect: NSRect(x: 0, y: 0, width: 560, height: 420), styleMask: [.titled, .closable, .resizable], backing: .buffered, defer: false)
    p.title = "Code scannen – Barcode oder QR-Code vor die Kamera halten"
    p.isReleasedWhenClosed = false
    p.level = .floating
    p.delegate = self
    let v = NSView(frame: NSRect(x: 0, y: 0, width: 560, height: 420))
    v.wantsLayer = true
    v.layer?.backgroundColor = NSColor.black.cgColor
    let preview = AVCaptureVideoPreviewLayer(session: s)
    preview.videoGravity = .resizeAspect
    preview.frame = v.bounds
    preview.autoresizingMask = [.layerWidthSizable, .layerHeightSizable]
    v.layer?.addSublayer(preview)
    // Zielrahmen in der Mitte
    let frame = CALayer()
    frame.borderColor = NSColor(calibratedRed: 0.97, green: 0.83, blue: 0.45, alpha: 0.95).cgColor
    frame.borderWidth = 3
    frame.cornerRadius = 14
    frame.frame = v.bounds.insetBy(dx: 110, dy: 120)
    frame.autoresizingMask = [.layerWidthSizable, .layerHeightSizable]
    v.layer?.addSublayer(frame)
    p.contentView = v
    p.center()
    NSApp.activate(ignoringOtherApps: true)
    p.makeKeyAndOrderFront(nil)
    done = result
    session = s
    panel = p
    queue.async { s.startRunning() }
  }

  func captureOutput(_ output: AVCaptureOutput, didOutput sampleBuffer: CMSampleBuffer, from connection: AVCaptureConnection) {
    // läuft auf der eigenen Warteschlange; höchstens etwa viermal pro Sekunde prüfen
    if Date().timeIntervalSince(last) < 0.25 { return }
    last = Date()
    guard let px = CMSampleBufferGetImageBuffer(sampleBuffer) else { return }
    let req = VNDetectBarcodesRequest()
    try? VNImageRequestHandler(cvPixelBuffer: px, options: [:]).perform([req])
    guard let hits = req.results as? [VNBarcodeObservation],
          let b = hits.first(where: { !($0.payloadStringValue ?? "").isEmpty }) else { return }
    let value = b.payloadStringValue ?? ""
    let format = JunelsScanner.format(b.symbology)
    DispatchQueue.main.async { self.finish(["value": value, "format": format]) }
  }

  func windowWillClose(_ notification: Notification) {
    finish(nil)
  }

  private func finish(_ value: Any?) {
    guard let r = done else { return }
    done = nil
    let s = session
    session = nil
    queue.async { s?.stopRunning() }
    if let p = panel {
      panel = nil
      p.delegate = nil
      p.close()
    }
    if value != nil { NSSound(named: "Tink")?.play() }
    r(value)
  }

  static func format(_ s: VNBarcodeSymbology) -> String {
    if s == .ean13 { return "EAN_13" }
    if s == .ean8 { return "EAN_8" }
    if s == .upce { return "UPC_E" }
    if s == .qr { return "QR" }
    if s == .code128 { return "CODE_128" }
    if s == .code39 { return "CODE_39" }
    if s == .code93 { return "CODE_93" }
    if s == .itf14 { return "ITF" }
    if s == .dataMatrix { return "DATA_MATRIX" }
    if s == .pdf417 { return "PDF417" }
    if s == .aztec { return "AZTEC" }
    return s.rawValue
  }

  /// Codes in einem Bild (Foto, Screenshot).
  static func decode(_ path: String) -> [[String: String]] {
    guard let img = NSImage(contentsOfFile: path),
          let cg = img.cgImage(forProposedRect: nil, context: nil, hints: nil) else { return [] }
    let req = VNDetectBarcodesRequest()
    try? VNImageRequestHandler(cgImage: cg, options: [:]).perform([req])
    let hits = (req.results as? [VNBarcodeObservation]) ?? []
    return hits.compactMap { b in
      guard let v = b.payloadStringValue, !v.isEmpty else { return nil }
      return ["value": v, "format": format(b.symbology)]
    }
  }
}
