import AppKit

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private let bridge = ChromeBridge()
    private let lyricsService = LyricsService()
    private let model = OverlayModel()
    private lazy var panel = OverlayPanel(model: model)
    private var statusItem: NSStatusItem!

    private var status: BridgeStatus = .chromeNotRunning
    private var snapshot: PlayerSnapshot?
    private var currentTrack: Track?
    private var lyrics: Lyrics?
    private var lyricsLoading = false
    private var lastPausedChange = Date()

    private let defaults = UserDefaults.standard
    private var enabled: Bool {
        get { defaults.object(forKey: "enabled") as? Bool ?? true }
        set { defaults.set(newValue, forKey: "enabled") }
    }
    private var offset: Double {
        get { defaults.double(forKey: "offset") }
        set { defaults.set(newValue, forKey: "offset") }
    }
    private var fontSize: Double {
        get { defaults.object(forKey: "fontSize") as? Double ?? 30 }
        set { defaults.set(newValue, forKey: "fontSize") }
    }
    private var showNext: Bool {
        get { defaults.object(forKey: "showNext") as? Bool ?? true }
        set { defaults.set(newValue, forKey: "showNext") }
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        model.fontSize = fontSize
        model.showNext = showNext

        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        statusItem.button?.image = NSImage(systemSymbolName: "music.mic", accessibilityDescription: "Letras")
        let menu = NSMenu()
        menu.delegate = self
        statusItem.menu = menu

        panel.reposition(fontSize: fontSize)

        Timer.scheduledTimer(withTimeInterval: 0.5, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.poll() }
        }
        Timer.scheduledTimer(withTimeInterval: 0.1, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.render() }
        }
        poll()
    }

    // MARK: - Polling

    private func poll() {
        let (newStatus, snap) = bridge.poll()
        status = newStatus
        if let snap, let old = snapshot, old.paused != snap.paused { lastPausedChange = Date() }
        snapshot = snap

        if let track = snap?.track, track != currentTrack {
            currentTrack = track
            lyrics = nil
            lyricsLoading = true
            Task { [weak self] in
                guard let self else { return }
                let result = await self.lyricsService.lyrics(for: track)
                guard self.currentTrack == track else { return }
                self.lyrics = result
                self.lyricsLoading = false
            }
        } else if snap == nil {
            currentTrack = nil
            lyrics = nil
        }
        panel.reposition(fontSize: fontSize)
    }

    // MARK: - Rendering

    private func estimatedPosition() -> Double? {
        guard let s = snapshot else { return nil }
        let elapsed = s.paused ? 0 : Date().timeIntervalSince(s.capturedAt)
        return s.position + elapsed
    }

    private func render() {
        guard enabled else { hidePanel(); return }

        switch status {
        case .notAuthorized:
            show(caption: L10n.t("Allow Singalong to control Chrome: System Settings › Privacy & Security › Automation",
                                "Permite a Singalong controlar Chrome: Ajustes del Sistema › Privacidad › Automatización"))
            return
        case .javascriptDisabled:
            show(caption: L10n.t("In Chrome, enable: View › Developer › Allow JavaScript from Apple Events",
                                "En Chrome activa: Ver › Desarrollador › Permitir JavaScript desde Apple Events"))
            return
        case .chromeNotRunning, .noYouTubeMusicTab, .error:
            hidePanel(); return
        case .ok:
            break
        }

        guard let snap = snapshot, let pos = estimatedPosition() else { hidePanel(); return }

        // Hide after being paused for a while.
        if snap.paused && Date().timeIntervalSince(lastPausedChange) > 20 { hidePanel(); return }
        model.dimmed = snap.paused

        guard let lyrics, !lyrics.lines.isEmpty else {
            let name = "\(snap.track.title) — \(snap.track.artist)"
            show(caption: lyricsLoading ? L10n.t("Looking for lyrics… \(name)", "Buscando letra… \(name)")
                                         : L10n.t("No lyrics available · \(name)", "Sin letra disponible · \(name)"),
                 autoHideAfter: lyricsLoading ? nil : 6, position: pos)
            return
        }

        let t = pos + offset
        let lines = lyrics.lines
        var idx: Int? = nil
        // Lines are sorted; binary search for the last line with time <= t.
        var lo = 0, hi = lines.count - 1
        while lo <= hi {
            let mid = (lo + hi) / 2
            if lines[mid].time <= t { idx = mid; lo = mid + 1 } else { hi = mid - 1 }
        }

        let current: String
        let nextIndexStart: Int
        if let i = idx {
            current = lines[i].text.isEmpty ? "♪" : lines[i].text
            nextIndexStart = i + 1
        } else {
            current = "♪"
            nextIndexStart = 0
        }
        let next = lines[nextIndexStart...].first { !$0.text.isEmpty }?.text ?? ""

        model.current = current
        model.next = next
        model.caption = lyrics.approximate ? L10n.t("≈ unsynced lyrics", "≈ letra sin sincronizar") : ""
        showPanel()
    }

    private func show(caption: String, autoHideAfter: Double? = nil, position: Double? = nil) {
        if let autoHideAfter, let position, position > autoHideAfter + 3 {
            // Only flash "no lyrics" near the start of the song.
            hidePanel(); return
        }
        model.current = ""
        model.next = ""
        model.caption = caption
        model.dimmed = false
        showPanel()
    }

    private func showPanel() {
        if !panel.isVisible { panel.orderFrontRegardless() }
    }

    private func hidePanel() {
        if panel.isVisible { panel.orderOut(nil) }
    }

    // MARK: - Menu

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()

        let info: String
        switch status {
        case .chromeNotRunning: info = L10n.t("Chrome is not open", "Chrome no está abierto")
        case .noYouTubeMusicTab: info = L10n.t("No YouTube Music tab", "No hay pestaña de YouTube Music")
        case .notAuthorized: info = L10n.t("Missing Automation permission for Chrome", "Falta permiso de Automatización para Chrome")
        case .javascriptDisabled: info = L10n.t("Enable 'Allow JavaScript from Apple Events' in Chrome", "Activa 'Permitir JavaScript desde Apple Events' en Chrome")
        case .error(let m): info = "Error: \(m)"
        case .ok:
            if let t = snapshot?.track {
                let state = lyricsLoading ? L10n.t("looking for lyrics…", "buscando letra…")
                    : lyrics == nil ? L10n.t("no lyrics", "sin letra")
                    : lyrics!.approximate ? L10n.t("approx. lyrics", "letra aprox.")
                    : L10n.t("synced lyrics", "letra sincronizada")
                info = "\(snapshot!.paused ? "⏸" : "▶︎") \(t.title) — \(t.artist) (\(state))"
            } else {
                info = L10n.t("YouTube Music: nothing playing", "YouTube Music: nada reproduciéndose")
            }
        }
        let infoItem = NSMenuItem(title: info, action: nil, keyEquivalent: "")
        infoItem.isEnabled = false
        menu.addItem(infoItem)
        menu.addItem(.separator())

        menu.addItem(item(enabled ? L10n.t("Hide subtitles", "Ocultar subtítulos") : L10n.t("Show subtitles", "Mostrar subtítulos"), #selector(toggleEnabled), "l"))
        menu.addItem(.separator())

        let offsetInfo = NSMenuItem(title: String(format: L10n.t("Lyrics offset: %+.1f s", "Desfase de la letra: %+.1f s"), offset), action: nil, keyEquivalent: "")
        offsetInfo.isEnabled = false
        menu.addItem(offsetInfo)
        menu.addItem(item(L10n.t("Show lyrics 0.5 s earlier", "Adelantar letra 0,5 s"), #selector(offsetForward), "+"))
        menu.addItem(item(L10n.t("Show lyrics 0.5 s later", "Retrasar letra 0,5 s"), #selector(offsetBack), "-"))
        menu.addItem(item(L10n.t("Reset offset", "Restablecer desfase"), #selector(offsetReset), "0"))
        menu.addItem(.separator())

        let sizeMenu = NSMenu()
        for (name, size) in [(L10n.t("Small", "Pequeño"), 22.0), (L10n.t("Medium", "Mediano"), 30.0),
                           (L10n.t("Large", "Grande"), 40.0), (L10n.t("Huge", "Enorme"), 52.0)] {
            let it = item(name, #selector(setSize(_:)), "")
            it.representedObject = size
            it.state = fontSize == size ? .on : .off
            sizeMenu.addItem(it)
        }
        let sizeItem = NSMenuItem(title: L10n.t("Text size", "Tamaño de letra"), action: nil, keyEquivalent: "")
        sizeItem.submenu = sizeMenu
        menu.addItem(sizeItem)

        let nextItem = item(L10n.t("Show next line", "Mostrar siguiente línea"), #selector(toggleNext), "")
        nextItem.state = showNext ? .on : .off
        menu.addItem(nextItem)

        menu.addItem(item(L10n.t("Search lyrics again", "Volver a buscar la letra"), #selector(refetch), "r"))
        let langMenu = NSMenu()
        for (lang, name) in [(AppLanguage.system, L10n.t("Automatic (system)", "Automático (sistema)")),
                             (.en, "English"), (.es, "Español")] {
            let it = item(name, #selector(setLanguage(_:)), "")
            it.representedObject = lang.rawValue
            it.state = L10n.language == lang ? .on : .off
            langMenu.addItem(it)
        }
        let langItem = NSMenuItem(title: L10n.t("Language", "Idioma"), action: nil, keyEquivalent: "")
        langItem.submenu = langMenu
        menu.addItem(langItem)

        menu.addItem(.separator())
        menu.addItem(item(L10n.t("Quit Singalong", "Salir de Singalong"), #selector(quit), "q"))
    }

    private func item(_ title: String, _ action: Selector, _ key: String) -> NSMenuItem {
        let it = NSMenuItem(title: title, action: action, keyEquivalent: key)
        it.target = self
        return it
    }

    @objc private func toggleEnabled() { enabled.toggle() }
    @objc private func offsetForward() { offset += 0.5 }
    @objc private func offsetBack() { offset -= 0.5 }
    @objc private func offsetReset() { offset = 0 }
    @objc private func toggleNext() { showNext.toggle(); model.showNext = showNext }
    @objc private func setSize(_ sender: NSMenuItem) {
        guard let size = sender.representedObject as? Double else { return }
        fontSize = size
        model.fontSize = size
        panel.reposition(fontSize: size)
    }
    @objc private func refetch() { currentTrack = nil; poll() }
    @objc private func setLanguage(_ sender: NSMenuItem) {
        guard let raw = sender.representedObject as? String, let lang = AppLanguage(rawValue: raw) else { return }
        L10n.language = lang
    }
    @objc private func quit() { NSApp.terminate(nil) }
}
