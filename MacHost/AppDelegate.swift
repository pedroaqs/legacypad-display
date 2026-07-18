import AppKit
import CoreGraphics

final class AppDelegate: NSObject, NSApplicationDelegate {
    private var statusItem: NSStatusItem!
    private var statusMenuItem: NSMenuItem!
    private var toggleMenuItem: NSMenuItem!
    private var virtualDisplay: IPDVirtualDisplay?
    private var streamer: ScreenStreamer?
    private var modeMenuItems: [NSMenuItem] = []
    private var displayMode = DisplayMode(
        rawValue: UserDefaults.standard.integer(forKey: "displayMode")
    ) ?? .nativeRetina
    private let transport = USBTransport()

    func applicationDidFinishLaunching(_ notification: Notification) {
        buildStatusItem()
        transport.onStatus = { [weak self] message in
            self?.statusMenuItem.title = message
        }
        start()
    }

    func applicationWillTerminate(_ notification: Notification) { stop() }

    private func buildStatusItem() {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        if let image = NSImage(systemSymbolName: "display.2", accessibilityDescription: "iPad Display") {
            image.isTemplate = true
            statusItem.button?.image = image
        } else {
            statusItem.button?.title = "▣"
        }
        statusItem.button?.toolTip = "iPad Display"

        let menu = NSMenu()
        statusMenuItem = NSMenuItem(title: "Preparando pantalla Retina…", action: nil, keyEquivalent: "")
        statusMenuItem.isEnabled = false
        menu.addItem(statusMenuItem)
        menu.addItem(.separator())

        for mode in [DisplayMode.nativeRetina, .moreSpace] {
            let item = NSMenuItem(
                title: mode.menuTitle,
                action: #selector(selectDisplayMode(_:)),
                keyEquivalent: ""
            )
            item.target = self
            item.tag = mode.rawValue
            modeMenuItems.append(item)
            menu.addItem(item)
        }
        updateModeMenuItems()
        menu.addItem(.separator())

        toggleMenuItem = NSMenuItem(title: "Detener pantalla", action: #selector(toggle), keyEquivalent: "")
        toggleMenuItem.target = self
        menu.addItem(toggleMenuItem)
        menu.addItem(.separator())
        let quitItem = NSMenuItem(title: "Salir de iPad Display", action: #selector(quitApplication), keyEquivalent: "q")
        quitItem.target = self
        menu.addItem(quitItem)
        statusItem.menu = menu
    }

    @objc private func quitApplication() { NSApp.terminate(nil) }

    @objc private func toggle() {
        if virtualDisplay == nil { start() } else { stop() }
    }

    @objc private func selectDisplayMode(_ sender: NSMenuItem) {
        guard let mode = DisplayMode(rawValue: sender.tag), mode != displayMode else { return }
        let wasRunning = virtualDisplay != nil
        if wasRunning { stop() }
        displayMode = mode
        UserDefaults.standard.set(mode.rawValue, forKey: "displayMode")
        updateModeMenuItems()
        if wasRunning { start() }
    }

    private func updateModeMenuItems() {
        for item in modeMenuItems {
            item.state = item.tag == displayMode.rawValue ? .on : .off
        }
    }

    private func start() {
        guard virtualDisplay == nil else { return }
        statusMenuItem.title = "Creando \(displayMode.menuTitle)…"
        guard let display = IPDVirtualDisplay.createWidth(
            UInt(displayMode.logicalWidth), height: UInt(displayMode.logicalHeight)
        ) else {
            statusMenuItem.title = "No se pudo crear la pantalla virtual"
            toggleMenuItem.title = "Reintentar"
            return
        }
        virtualDisplay = display
        scheduleRightSidePlacement(for: display.displayID)
        transport.start()
        let streamer = ScreenStreamer(
            displayID: display.displayID,
            displayMode: displayMode,
            transport: transport
        )
        self.streamer = streamer
        streamer.start { [weak self] error in
            guard let self = self else { return }
            if let error = error {
                self.statusMenuItem.title = "Captura bloqueada: \(error.localizedDescription)"
            } else {
                self.statusMenuItem.title = "Pantalla lista; esperando el iPad por USB…"
            }
        }
        toggleMenuItem.title = "Detener pantalla"
    }

    private func scheduleRightSidePlacement(for displayID: CGDirectDisplayID) {
        placeToRightOfMainDisplay(displayID)
        for delay in [0.25, 0.75, 1.5] {
            DispatchQueue.main.asyncAfter(deadline: .now() + delay) { [weak self] in
                guard let self = self,
                      self.virtualDisplay?.displayID == displayID else { return }
                self.placeToRightOfMainDisplay(displayID)
            }
        }
    }

    private func placeToRightOfMainDisplay(_ displayID: CGDirectDisplayID) {
        let mainDisplayID = CGMainDisplayID()
        guard displayID != mainDisplayID else { return }
        let mainBounds = CGDisplayBounds(mainDisplayID)
        let desiredOrigin = CGPoint(x: mainBounds.maxX, y: mainBounds.minY)
        let currentOrigin = CGDisplayBounds(displayID).origin
        guard currentOrigin != desiredOrigin else { return }

        var configuration: CGDisplayConfigRef?
        guard CGBeginDisplayConfiguration(&configuration) == .success,
              let configuration = configuration else { return }

        let result = CGConfigureDisplayOrigin(
            configuration,
            displayID,
            Int32(desiredOrigin.x),
            Int32(desiredOrigin.y)
        )
        if result == .success {
            CGCompleteDisplayConfiguration(configuration, .forSession)
        } else {
            CGCancelDisplayConfiguration(configuration)
        }
    }

    private func stop() {
        streamer?.stop()
        streamer = nil
        transport.stop()
        virtualDisplay?.invalidate()
        virtualDisplay = nil
        statusMenuItem?.title = "Pantalla detenida"
        toggleMenuItem?.title = "Iniciar pantalla"
    }
}
