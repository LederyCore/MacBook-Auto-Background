import AppKit
import SwiftUI
import LidAwakeCore

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSPopoverDelegate {
    private var statusItem: NSStatusItem!
    private var popover: NSPopover!
    private var remoteSettingsWindow: NSWindow?
    private var sigIntSource: DispatchSourceSignal?
    private var sigTermSource: DispatchSourceSignal?

    let controller = AppController()

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)

        setupStatusItem()
        setupPopover()
        setupSignalHandlers()

        controller.onStatusBarNeedsUpdate = { [weak self] in
            self?.updateStatusItemAppearance()
        }
        controller.onRequestClosePopover = { [weak self] in
            self?.popover.performClose(nil)
        }
        controller.onRequestOpenRemoteSettings = { [weak self] in
            self?.showRemoteSettingsWindow()
        }
        controller.onRequestQuit = {
            NSApp.terminate(nil)
        }

        controller.start()
        updateStatusItemAppearance()
    }

    func applicationWillTerminate(_ notification: Notification) {
        controller.performFailSafeCleanup(allowAdminPrompt: true)
    }

    // MARK: - Menu Bar Item

    private func setupStatusItem() {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        guard let button = statusItem.button else { return }
        button.imagePosition = .imageLeading
        button.action = #selector(togglePopover(_:))
        button.target = self
        button.sendAction(on: [.leftMouseUp, .rightMouseUp])
    }

    private func setupPopover() {
        popover = NSPopover()
        popover.behavior = .transient
        popover.animates = true
        popover.delegate = self

        let rootView = PopoverContentView(controller: controller, settings: controller.settings)
        let hostingController = NSHostingController(rootView: rootView)
        popover.contentViewController = hostingController
        popover.contentSize = NSSize(width: 344, height: 540)
    }

    @objc private func togglePopover(_ sender: AnyObject?) {
        guard let button = statusItem.button else { return }

        if popover.isShown {
            popover.performClose(sender)
        } else {
            controller.refreshSystemStates(isInitialLaunch: false)
            popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
            NSApp.activate(ignoringOtherApps: true)
            popover.contentViewController?.view.window?.makeKey()
        }
    }

    private func updateStatusItemAppearance() {
        guard let button = statusItem?.button else { return }

        let isActive = controller.isAwakeActive
        let isLowBatteryWarning = isActive &&
            controller.batteryStatus.hasBattery &&
            controller.batteryStatus.isOnBatteryPower &&
            controller.settings.batteryCutoffEnabled &&
            controller.batteryStatus.percentage <= controller.settings.preWarningThresholdPercent

        let symbolName = isActive ? "cup.and.saucer.fill" : "moon.zzz"
        let accessibilityText = isActive
            ? L10n.tr(en: "LidAwake Active (Sleep Prevention ON)", ko: "LidAwake 활성 (잠자기 방지 켜짐)")
            : L10n.tr(en: "LidAwake Inactive (Normal Sleep)", ko: "LidAwake 비활성 (일반 잠자기)")

        if let baseImage = NSImage(systemSymbolName: symbolName, accessibilityDescription: accessibilityText) {
            if isActive {
                let tint: NSColor = isLowBatteryWarning ? .systemOrange : .systemGreen
                let config = NSImage.SymbolConfiguration(pointSize: 14, weight: .semibold)
                    .applying(NSImage.SymbolConfiguration(paletteColors: [tint]))
                let configured = baseImage.withSymbolConfiguration(config) ?? baseImage
                configured.isTemplate = false
                button.image = configured
            } else {
                let config = NSImage.SymbolConfiguration(pointSize: 14, weight: .regular)
                let configured = baseImage.withSymbolConfiguration(config) ?? baseImage
                configured.isTemplate = true
                button.image = configured
            }
        }

        if isActive,
           controller.timerEndDate != nil,
           controller.settings.showCountdownInMenuBar {
            let formatted = " " + TimeFormatting.formatMenuBarCountdown(seconds: controller.remainingSeconds)
            let attributes: [NSAttributedString.Key: Any] = [
                .font: NSFont.monospacedDigitSystemFont(ofSize: 12, weight: .medium)
            ]
            button.attributedTitle = NSAttributedString(string: formatted, attributes: attributes)
        } else {
            button.attributedTitle = NSAttributedString(string: "")
            button.title = ""
        }

        var tooltip = isActive
            ? L10n.tr(en: "LidAwake: Sleep Prevention ON", ko: "LidAwake: 잠자기 방지 켜짐")
            : L10n.tr(en: "LidAwake: Sleep Prevention OFF", ko: "LidAwake: 잠자기 방지 꺼짐")
        if controller.batteryStatus.hasBattery {
            tooltip += " (\(controller.batteryStatus.summaryText))"
        }
        button.toolTip = tooltip
    }

    // MARK: - Dedicated Remote Notification Settings Window

    private func showRemoteSettingsWindow() {
        popover.performClose(nil)

        if let existing = remoteSettingsWindow {
            existing.makeKeyAndOrderFront(nil)
            NSApp.activate(ignoringOtherApps: true)
            return
        }

        let settingsView = RemoteNotificationSettingsView(
            controller: controller,
            settings: controller.settings
        )
        let hostingController = NSHostingController(rootView: settingsView)

        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 460, height: 560),
            styleMask: [.titled, .closable, .miniaturizable],
            backing: .buffered,
            defer: false
        )
        window.title = L10n.tr(
            en: "LidAwake — Remote Notification Settings",
            ko: "LidAwake — 원격 알림 설정"
        )
        window.contentViewController = hostingController
        window.isReleasedWhenClosed = false
        window.center()
        window.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)

        remoteSettingsWindow = window
    }

    // MARK: - POSIX Signal Fail-Safe (SIGINT / SIGTERM)

    private func setupSignalHandlers() {
        signal(SIGINT, SIG_IGN)
        signal(SIGTERM, SIG_IGN)

        let intSource = DispatchSource.makeSignalSource(signal: SIGINT, queue: .main)
        intSource.setEventHandler { [weak self] in
            self?.controller.performFailSafeCleanup(allowAdminPrompt: false)
            exit(0)
        }
        intSource.resume()
        sigIntSource = intSource

        let termSource = DispatchSource.makeSignalSource(signal: SIGTERM, queue: .main)
        termSource.setEventHandler { [weak self] in
            self?.controller.performFailSafeCleanup(allowAdminPrompt: false)
            exit(0)
        }
        termSource.resume()
        sigTermSource = termSource
    }
}
