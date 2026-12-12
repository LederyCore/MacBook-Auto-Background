import Foundation
import AppKit
import Combine
import LidAwakeCore

enum AutoDisableReason {
    case timerExpired
    case batteryCutoff(threshold: Int, shouldNotify: Bool)
}

@MainActor
final class AppController: ObservableObject {
    // MARK: - Core Dependencies

    let settings: AppSettings
    private let sleepAssertion = SleepAssertionService()
    private let pmsetService = PmsetService()
    private let batteryMonitor = BatteryMonitorService()
    private let keychain = KeychainStore()
    private let localNotifications = LocalNotificationService()
    private let remoteNotifications = RemoteNotificationService()
    private let loginItemService = LoginItemService()

    // MARK: - Published Runtime State

    @Published private(set) var isAwakeActive: Bool = false
    @Published private(set) var isTransitioning: Bool = false
    @Published private(set) var systemSleepDisabled: Bool? = nil
    @Published private(set) var wasRecoveredFromPreviousSession: Bool = false

    @Published private(set) var batteryStatus: BatteryStatus = .initial

    @Published private(set) var timerEndDate: Date? = nil
    @Published private(set) var remainingSeconds: TimeInterval = 0

    @Published private(set) var passwordlessSudoEnabled: Bool = false
    @Published private(set) var loginItemState: LoginItemState = .disabled

    @Published var statusBannerMessage: String? = nil
    @Published var statusBannerIsError: Bool = false

    @Published var isSendingTestNotification: Bool = false
    @Published var lastTestResults: [ChannelSendResult] = []
    @Published var remoteSecretsSavedNotice: String? = nil

    // MARK: - Keychain-Backed Remote Credentials

    @Published var discordWebhookURL: String = ""
    @Published var ntfyTopicURL: String = ""
    @Published var ntfyAccessToken: String = ""
    @Published var telegramBotToken: String = ""
    @Published var telegramChatID: String = ""

    // MARK: - Callbacks to AppDelegate

    var onStatusBarNeedsUpdate: (() -> Void)?
    var onRequestClosePopover: (() -> Void)?
    var onRequestOpenRemoteSettings: (() -> Void)?
    var onRequestQuit: (() -> Void)?

    // MARK: - Internal State

    private var batteryEvaluator = BatterySafetyEvaluator()
    private var countdownTimer: Timer?
    private var settingsCancellable: AnyCancellable?
    private var hasCleanedUpForTermination: Bool = false

    init(settings: AppSettings? = nil) {
        self.settings = settings ?? AppSettings()
        loadSecretsFromKeychain()

        settingsCancellable = self.settings.objectWillChange.sink { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.onStatusBarNeedsUpdate?()
                self?.evaluateBatteryPolicy()
            }
        }
    }

    // MARK: - Lifecycle

    func start() {
        localNotifications.requestAuthorizationIfNeeded()

        batteryMonitor.start { [weak self] status in
            Task { @MainActor [weak self] in
                self?.handleBatteryUpdate(status)
            }
        }

        refreshSystemStates(isInitialLaunch: true)
    }

    func stop() {
        stopCountdownTimer()
        batteryMonitor.stop()
    }

    /// Refreshes `pmset -g`, sudoers status, login item status, and battery reading.
    func refreshSystemStates(isInitialLaunch: Bool = false) {
        loginItemState = loginItemService.currentState()
        batteryMonitor.emitCurrentStatus()

        let pmset = self.pmsetService
        Task.detached(priority: .userInitiated) {
            let sleepDisabled = pmset.readSleepDisabled()
            let sudoReady = pmset.isPasswordlessSudoConfigured()

            await MainActor.run { [weak self] in
                guard let self else { return }
                self.systemSleepDisabled = sleepDisabled
                self.passwordlessSudoEnabled = sudoReady

                if isInitialLaunch, sleepDisabled == true {
                    self.sleepAssertion.acquire()
                    self.isAwakeActive = true
                    self.wasRecoveredFromPreviousSession = true
                    self.showBanner(
                        L10n.tr(
                            en: "SleepDisabled=1 was still active from a previous session and has been synced.",
                            ko: "이전 세션에서 SleepDisabled=1이 유지되고 있어 활성 상태로 동기화되었습니다."
                        ),
                        isError: false
                    )
                    self.evaluateBatteryPolicy()
                } else if !isInitialLaunch, !self.isTransitioning, let sleepDisabled {
                    // Keep UI synchronized if SleepDisabled was altered externally via Terminal.
                    if sleepDisabled != self.isAwakeActive {
                        if sleepDisabled {
                            self.sleepAssertion.acquire()
                            self.isAwakeActive = true
                        } else {
                            self.sleepAssertion.release()
                            self.clearTimerToIndefinite()
                            self.isAwakeActive = false
                        }
                    }
                }

                self.onStatusBarNeedsUpdate?()
            }
        }
    }

    // MARK: - Primary Keep-Awake Control

    func setAwakeEnabled(_ enable: Bool) {
        guard !isTransitioning else { return }
        clearBanner()

        if enable {
            enableKeepAwake()
        } else {
            disableKeepAwakeManually()
        }
    }

    private func enableKeepAwake() {
        if batteryStatus.hasBattery,
           batteryStatus.isOnBatteryPower,
           settings.batteryCutoffEnabled,
           batteryStatus.percentage <= settings.cutoffPercentInt {
            let pct = batteryStatus.percentage
            let cutoff = settings.cutoffPercentInt
            showBanner(
                L10n.tr(
                    en: "Current battery (\(pct)%) is at or below the safety cutoff (\(cutoff)%). Connect power or lower the threshold.",
                    ko: "현재 배터리(\(pct)%)가 안전 차단 기준(\(cutoff)%) 이하입니다. 충전기를 연결하거나 기준치를 낮춰 주세요."
                ),
                isError: true
            )
            onStatusBarNeedsUpdate?()
            return
        }

        isTransitioning = true
        let pmset = self.pmsetService

        Task.detached(priority: .userInitiated) {
            do {
                try pmset.setSleepDisabled(true, allowAdminPrompt: true)
                let verified = pmset.readSleepDisabled()
                await MainActor.run { [weak self] in
                    guard let self else { return }
                    self.isTransitioning = false
                    self.systemSleepDisabled = verified
                    self.sleepAssertion.acquire()
                    self.isAwakeActive = true
                    self.wasRecoveredFromPreviousSession = false
                    self.batteryEvaluator.resetForNewSession()
                    self.applySelectedTimerPreset()
                    self.onStatusBarNeedsUpdate?()
                    self.evaluateBatteryPolicy()
                }
            } catch {
                let verified = pmset.readSleepDisabled()
                await MainActor.run { [weak self] in
                    guard let self else { return }
                    self.isTransitioning = false
                    self.systemSleepDisabled = verified
                    self.sleepAssertion.release()
                    self.isAwakeActive = verified == true
                    self.showBanner(error.localizedDescription, isError: true)
                    self.onStatusBarNeedsUpdate?()
                }
            }
        }
    }

    private func disableKeepAwakeManually() {
        isTransitioning = true
        stopCountdownTimer()
        timerEndDate = nil
        remainingSeconds = 0
        sleepAssertion.release()

        let pmset = self.pmsetService
        Task.detached(priority: .userInitiated) {
            do {
                try pmset.setSleepDisabled(false, allowAdminPrompt: true)
                let verified = pmset.readSleepDisabled()
                await MainActor.run { [weak self] in
                    guard let self else { return }
                    self.isTransitioning = false
                    self.systemSleepDisabled = verified
                    self.isAwakeActive = verified == true
                    self.wasRecoveredFromPreviousSession = false
                    self.onStatusBarNeedsUpdate?()
                }
            } catch {
                let verified = pmset.readSleepDisabled()
                await MainActor.run { [weak self] in
                    guard let self else { return }
                    self.isTransitioning = false
                    self.systemSleepDisabled = verified
                    if verified == true {
                        // Still SleepDisabled=1 on OS side: re-sync UI truthfully.
                        self.sleepAssertion.acquire()
                        self.isAwakeActive = true
                    } else {
                        self.isAwakeActive = false
                    }
                    self.showBanner(error.localizedDescription, isError: true)
                    self.onStatusBarNeedsUpdate?()
                }
            }
        }
    }

    // MARK: - Automatic Disable (Battery Cutoff / Timer Expiration)

    private func performAutoDisable(reason: AutoDisableReason) {
        guard isAwakeActive, !isTransitioning else { return }
        isTransitioning = true
        stopCountdownTimer()
        timerEndDate = nil
        remainingSeconds = 0

        let currentBattery = self.batteryStatus
        let remoteConfig = self.buildRemoteChannelConfig()
        let shouldSendRemote: Bool
        let payload: AlertPayload
        let localTitle: String
        let localBody: String

        switch reason {
        case .timerExpired:
            shouldSendRemote = settings.remoteNotificationsEnabled && settings.notifyOnTimerExpired && remoteConfig.hasAnyActiveChannel
            localTitle = L10n.tr(
                en: "Timer Expired — Sleep Prevention Disabled",
                ko: "타이머 만료 — 잠자기 방지 해제"
            )
            localBody = L10n.tr(
                en: "The configured duration ended. Sleep prevention was turned off and SleepDisabled was restored to 0.",
                ko: "설정한 유지 시간이 종료되어 잠자기 방지를 자동으로 해제하고 SleepDisabled를 0으로 원복했습니다."
            )
            payload = makePayload(
                event: .timerExpired,
                detail: localBody,
                battery: currentBattery
            )

        case .batteryCutoff(let threshold, let shouldNotify):
            shouldSendRemote = shouldNotify && settings.remoteNotificationsEnabled && settings.notifyOnBatteryCutoff && remoteConfig.hasAnyActiveChannel
            localTitle = L10n.tr(
                en: "Battery Safety Cutoff (\(currentBattery.percentage)%)",
                ko: "배터리 안전 차단 (\(currentBattery.percentage)%)"
            )
            localBody = L10n.tr(
                en: "Battery dropped to or below \(threshold)%. Sleep prevention was turned off and SleepDisabled was restored to 0.",
                ko: "배터리가 설정 기준(\(threshold)%) 이하로 떨어져 잠자기 방지를 자동 해제하고 SleepDisabled를 0으로 원복했습니다."
            )
            payload = makePayload(
                event: .batteryCutoff,
                detail: localBody,
                battery: currentBattery
            )
        }

        let pmset = self.pmsetService
        let remoteSvc = self.remoteNotifications

        Task { [weak self] in
            guard let self else { return }

            // 1. Send remote notifications FIRST (bounded by 4.5s timeout) before restoring disablesleep 0
            //    so network stays up while the alert is transmitted.
            if shouldSendRemote {
                _ = await remoteSvc.sendAll(payload: payload, config: remoteConfig, hardTimeoutSeconds: 4.5)
            }

            // 2. Release IOKit assertion and restore `pmset -a disablesleep 0`.
            self.sleepAssertion.release()

            let (restoreError, verifiedSleepDisabled): (String?, Bool?) = await Task.detached(priority: .userInitiated) {
                do {
                    // Use non-interactive `sudo -n` first so background/lid-closed auto-disable never hangs.
                    try pmset.setSleepDisabled(false, allowAdminPrompt: false)
                    return (nil, pmset.readSleepDisabled())
                } catch {
                    let msg = L10n.tr(
                        en: "Automatic SleepDisabled restore failed because passwordless permission is not configured. Enable it in System & Permissions.",
                        ko: "비밀번호 없는 권한이 설정되지 않아 자동 SleepDisabled 원복에 실패했습니다. 설정에서 권한을 활성화해 주세요."
                    )
                    return (msg, pmset.readSleepDisabled())
                }
            }.value

            self.isTransitioning = false
            self.systemSleepDisabled = verifiedSleepDisabled
            self.isAwakeActive = (verifiedSleepDisabled == true)
            self.wasRecoveredFromPreviousSession = false

            if let restoreError {
                self.showBanner(restoreError, isError: true)
                self.localNotifications.post(title: localTitle, body: restoreError)
            } else {
                self.showBanner(localTitle, isError: false)
                self.localNotifications.post(title: localTitle, body: localBody)
            }

            self.onStatusBarNeedsUpdate?()
        }
    }

    // MARK: - Quick Action: Display Sleep Now

    func sleepDisplayNow() {
        onRequestClosePopover?()
        let pmset = self.pmsetService
        // Small delay so releasing the mouse button does not immediately wake the display.
        DispatchQueue.global(qos: .userInitiated).asyncAfter(deadline: .now() + 0.35) {
            do {
                try pmset.sleepDisplayNow()
            } catch {
                Task { @MainActor [weak self] in
                    self?.showBanner(error.localizedDescription, isError: true)
                }
            }
        }
    }

    // MARK: - Timer Controls

    func selectTimerPreset(_ preset: TimerPreset) {
        settings.selectedTimerPreset = preset
        if isAwakeActive {
            applySelectedTimerPreset()
        }
    }

    func applyCustomTimerDuration(hours: Int, minutes: Int) {
        settings.customTimerHours = max(0, min(23, hours))
        settings.customTimerMinutes = max(0, min(59, minutes))
        if settings.customTimerHours == 0 && settings.customTimerMinutes == 0 {
            settings.customTimerMinutes = 1
        }
        settings.selectedTimerPreset = .custom
        if isAwakeActive {
            applySelectedTimerPreset()
        }
    }

    func applySelectedTimerPreset() {
        if let seconds = settings.selectedTimerPreset.durationSeconds(customMinutes: settings.totalCustomMinutes) {
            startCountdown(duration: seconds)
        } else {
            clearTimerToIndefinite()
        }
    }

    func extendTimer(byMinutes minutes: Int) {
        guard isAwakeActive else { return }
        let addedSeconds = TimeInterval(minutes * 60)
        if let currentEnd = timerEndDate {
            let newEnd = max(Date(), currentEnd).addingTimeInterval(addedSeconds)
            startCountdown(endDate: newEnd)
        } else {
            startCountdown(duration: addedSeconds)
        }
    }

    func clearTimerToIndefinite() {
        stopCountdownTimer()
        timerEndDate = nil
        remainingSeconds = 0
        onStatusBarNeedsUpdate?()
    }

    private func startCountdown(duration: TimeInterval) {
        startCountdown(endDate: Date().addingTimeInterval(max(1, duration)))
    }

    private func startCountdown(endDate: Date) {
        stopCountdownTimer()
        timerEndDate = endDate
        updateRemainingTime()

        let timer = Timer(timeInterval: 1.0, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.handleCountdownTick()
            }
        }
        RunLoop.main.add(timer, forMode: .common)
        countdownTimer = timer
        onStatusBarNeedsUpdate?()
    }

    private func stopCountdownTimer() {
        countdownTimer?.invalidate()
        countdownTimer = nil
    }

    private func handleCountdownTick() {
        updateRemainingTime()
        if let endDate = timerEndDate, Date() >= endDate {
            performAutoDisable(reason: .timerExpired)
        }
    }

    private func updateRemainingTime() {
        guard let endDate = timerEndDate else {
            remainingSeconds = 0
            return
        }
        remainingSeconds = max(0, endDate.timeIntervalSinceNow)
        onStatusBarNeedsUpdate?()
    }

    // MARK: - Battery Monitoring & Policy

    private func handleBatteryUpdate(_ status: BatteryStatus) {
        batteryStatus = status
        evaluateBatteryPolicy()
        onStatusBarNeedsUpdate?()
    }

    private func evaluateBatteryPolicy() {
        let action = batteryEvaluator.evaluate(
            reading: batteryStatus.reading,
            isAwakeActive: isAwakeActive && !isTransitioning,
            config: settings.batteryPolicyConfig
        )

        switch action {
        case .none:
            break

        case .sendPreWarning(let warningThreshold, let cutoffThreshold):
            let pct = batteryStatus.percentage
            let title = L10n.tr(
                en: "Low Battery Pre-Warning (\(pct)%)",
                ko: "배터리 부족 사전 경고 (\(pct)%)"
            )
            let body = L10n.tr(
                en: "Battery is at or below \(warningThreshold)%. Sleep prevention will automatically disable at \(cutoffThreshold)%.",
                ko: "배터리가 \(warningThreshold)% 이하입니다. \(cutoffThreshold)% 도달 시 잠자기 방지가 자동 해제됩니다."
            )
            localNotifications.post(title: title, body: body)

            let remoteConfig = buildRemoteChannelConfig()
            if settings.remoteNotificationsEnabled,
               settings.notifyOnPreWarning,
               remoteConfig.hasAnyActiveChannel {
                let payload = makePayload(event: .lowBatteryPreWarning, detail: body, battery: batteryStatus)
                let remoteSvc = self.remoteNotifications
                Task {
                    _ = await remoteSvc.sendAll(payload: payload, config: remoteConfig, hardTimeoutSeconds: 4.5)
                }
            }

        case .triggerCutoff(let threshold, let shouldNotify):
            performAutoDisable(reason: .batteryCutoff(threshold: threshold, shouldNotify: shouldNotify))
        }
    }

    // MARK: - Passwordless Sudo Setup

    func installPasswordlessSudo() {
        clearBanner()
        let pmset = self.pmsetService
        Task.detached(priority: .userInitiated) {
            do {
                try pmset.installPasswordlessSudo()
                let configured = pmset.isPasswordlessSudoConfigured()
                await MainActor.run { [weak self] in
                    guard let self else { return }
                    self.passwordlessSudoEnabled = configured
                    if configured {
                        self.showBanner(
                            L10n.tr(
                                en: "Passwordless toggle permission has been enabled.",
                                ko: "비밀번호 없는 토글 권한이 설정되었습니다."
                            ),
                            isError: false
                        )
                    } else {
                        self.showBanner(
                            L10n.tr(
                                en: "The sudoers file was created, but sudo verification failed.",
                                ko: "권한 파일이 생성되었지만 sudo 확인에 실패했습니다."
                            ),
                            isError: true
                        )
                    }
                }
            } catch {
                await MainActor.run { [weak self] in
                    self?.showBanner(error.localizedDescription, isError: true)
                }
            }
        }
    }

    func removePasswordlessSudo() {
        clearBanner()
        let pmset = self.pmsetService
        Task.detached(priority: .userInitiated) {
            do {
                try pmset.removePasswordlessSudo()
                let configured = pmset.isPasswordlessSudoConfigured()
                await MainActor.run { [weak self] in
                    guard let self else { return }
                    self.passwordlessSudoEnabled = configured
                    self.showBanner(
                        L10n.tr(
                            en: "Passwordless toggle permission has been removed.",
                            ko: "비밀번호 없는 토글 권한이 해제되었습니다."
                        ),
                        isError: false
                    )
                }
            } catch {
                await MainActor.run { [weak self] in
                    self?.showBanner(error.localizedDescription, isError: true)
                }
            }
        }
    }

    // MARK: - Login Item (SMAppService)

    func setLoginItemEnabled(_ enabled: Bool) {
        clearBanner()
        let result = loginItemService.setEnabled(enabled)
        switch result {
        case .success(let newState):
            loginItemState = newState
            if newState == .requiresApproval {
                showBanner(
                    L10n.tr(
                        en: "Please allow LidAwake in System Settings > General > Login Items.",
                        ko: "macOS 시스템 설정 > 로그인 항목에서 LidAwake를 허용해 주세요."
                    ),
                    isError: false
                )
            }
        case .failure(let error):
            loginItemState = loginItemService.currentState()
            showBanner(error.localizedDescription, isError: true)
        }
    }

    func openLoginItemsSettings() {
        loginItemService.openSystemSettings()
    }

    var isInstalledInApplications: Bool {
        loginItemService.isInstalledInApplications
    }

    // MARK: - Remote Secrets & Test Alert

    func loadSecretsFromKeychain() {
        discordWebhookURL = keychain.load(for: .discordWebhookURL)
        ntfyTopicURL = keychain.load(for: .ntfyTopicURL)
        ntfyAccessToken = keychain.load(for: .ntfyAccessToken)
        telegramBotToken = keychain.load(for: .telegramBotToken)
        telegramChatID = keychain.load(for: .telegramChatID)
    }

    func saveRemoteSecrets() {
        keychain.save(discordWebhookURL, for: .discordWebhookURL)
        keychain.save(ntfyTopicURL, for: .ntfyTopicURL)
        keychain.save(ntfyAccessToken, for: .ntfyAccessToken)
        keychain.save(telegramBotToken, for: .telegramBotToken)
        keychain.save(telegramChatID, for: .telegramChatID)

        remoteSecretsSavedNotice = L10n.tr(
            en: "Saved securely to Keychain.",
            ko: "Keychain에 안전하게 저장되었습니다."
        )
        Task { [weak self] in
            try? await Task.sleep(nanoseconds: 2_500_000_000)
            await MainActor.run {
                self?.remoteSecretsSavedNotice = nil
            }
        }
    }

    func sendTestNotification() {
        guard !isSendingTestNotification else { return }
        saveRemoteSecrets()

        let config = buildRemoteChannelConfig()
        guard settings.discordEnabled || settings.ntfyEnabled || settings.telegramEnabled else {
            lastTestResults = [
                ChannelSendResult(
                    channel: .discord,
                    success: false,
                    message: L10n.tr(
                        en: "No remote notification channel is enabled. Turn on at least one channel.",
                        ko: "활성화된 원격 알림 채널이 없습니다. 채널을 하나 이상 켜주세요."
                    )
                )
            ]
            return
        }

        isSendingTestNotification = true
        lastTestResults = []

        let payload = makePayload(
            event: .test,
            detail: L10n.tr(
                en: "This is a LidAwake remote notification test. Alerts will be delivered here on battery cutoff or timer expiration.",
                ko: "LidAwake 원격 알림 연결 테스트 메시지입니다. 배터리 차단 또는 타이머 만료 시 이 채널로 알림이 전송됩니다."
            ),
            battery: batteryStatus
        )
        let remoteSvc = self.remoteNotifications

        Task { [weak self] in
            let results = await remoteSvc.sendAll(payload: payload, config: config, hardTimeoutSeconds: 6.0)
            await MainActor.run { [weak self] in
                guard let self else { return }
                self.isSendingTestNotification = false
                self.lastTestResults = results
            }
        }
    }

    // MARK: - Fail-Safe Cleanup on Termination / Signal

    /// Synchronously releases the IOKit assertion and restores `pmset -a disablesleep 0`.
    func performFailSafeCleanup(allowAdminPrompt: Bool) {
        guard !hasCleanedUpForTermination else { return }
        hasCleanedUpForTermination = true

        stop()
        sleepAssertion.release()

        let needsRestore = isAwakeActive || systemSleepDisabled == true || pmsetService.readSleepDisabled() == true
        if needsRestore {
            try? pmsetService.setSleepDisabled(false, allowAdminPrompt: allowAdminPrompt)
        }
    }

    func requestQuit() {
        onRequestQuit?()
    }

    func openRemoteSettings() {
        onRequestOpenRemoteSettings?()
    }

    // MARK: - Helpers

    func buildRemoteChannelConfig() -> RemoteChannelConfig {
        RemoteChannelConfig(
            discordEnabled: settings.discordEnabled,
            discordWebhookURL: discordWebhookURL,
            ntfyEnabled: settings.ntfyEnabled,
            ntfyTopicURL: ntfyTopicURL,
            ntfyAccessToken: ntfyAccessToken,
            telegramEnabled: settings.telegramEnabled,
            telegramBotToken: telegramBotToken,
            telegramChatID: telegramChatID
        )
    }

    private func makePayload(
        event: AlertEventKind,
        detail: String,
        battery: BatteryStatus
    ) -> AlertPayload {
        let deviceName = Host.current().localizedName ?? ProcessInfo.processInfo.hostName
        return AlertPayload(
            event: event,
            deviceName: deviceName,
            batterySummary: battery.summaryText,
            batteryPercentage: battery.hasBattery ? battery.percentage : nil,
            powerStateText: battery.powerSource.displayText,
            detailMessage: detail,
            timestamp: Date()
        )
    }

    func showBanner(_ message: String, isError: Bool) {
        statusBannerMessage = message
        statusBannerIsError = isError
    }

    func clearBanner() {
        statusBannerMessage = nil
        statusBannerIsError = false
    }
}
