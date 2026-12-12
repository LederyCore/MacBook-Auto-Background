import SwiftUI
import LidAwakeCore

struct PopoverContentView: View {
    @ObservedObject var controller: AppController
    @ObservedObject var settings: AppSettings

    @State private var isRemoteExpanded: Bool = false
    @State private var isSystemExpanded: Bool = false

    private var awakeBinding: Binding<Bool> {
        Binding(
            get: { controller.isAwakeActive },
            set: { controller.setAwakeEnabled($0) }
        )
    }

    private var loginItemBinding: Binding<Bool> {
        Binding(
            get: { controller.loginItemState.isEnabled },
            set: { controller.setLoginItemEnabled($0) }
        )
    }

    var body: some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    mainControlCard

                    if let banner = controller.statusBannerMessage {
                        statusBannerView(message: banner, isError: controller.statusBannerIsError)
                    }

                    if controller.isAwakeActive, let endDate = controller.timerEndDate {
                        activeCountdownBanner(endDate: endDate)
                    }

                    TimerSectionView(controller: controller, settings: settings)

                    SafetySectionView(controller: controller, settings: settings)

                    RemoteSettingsSummaryView(
                        controller: controller,
                        settings: settings,
                        isExpanded: $isRemoteExpanded
                    )

                    systemAndPermissionSection
                }
                .padding(14)
            }

            Divider()

            footerBar
        }
        .frame(width: 344, height: 556)
    }

    // MARK: - Main Control Card

    private var mainControlCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 10) {
                Image(systemName: controller.isAwakeActive ? "cup.and.saucer.fill" : "moon.zzz")
                    .font(.system(size: 20, weight: .semibold))
                    .foregroundColor(controller.isAwakeActive ? .green : .secondary)
                    .frame(width: 28)

                VStack(alignment: .leading, spacing: 2) {
                    Text("덮개 닫기 잠자기 방지")
                        .font(.headline)
                    Text(controller.isAwakeActive ? "활성화됨 · 백그라운드 작업 유지 중" : "비활성 · macOS 기본 잠자기")
                        .font(.caption)
                        .foregroundColor(.secondary)
                }

                Spacer()

                if controller.isTransitioning {
                    ProgressView()
                        .controlSize(.small)
                } else {
                    Toggle("", isOn: awakeBinding)
                        .labelsHidden()
                        .toggleStyle(.switch)
                }
            }

            Divider()

            HStack(spacing: 12) {
                HStack(spacing: 5) {
                    Circle()
                        .fill(sleepDisabledIndicatorColor)
                        .frame(width: 7, height: 7)
                    Text("SleepDisabled: \(sleepDisabledLabel)")
                        .font(.caption.monospacedDigit())
                        .foregroundColor(.secondary)
                }

                Spacer()

                HStack(spacing: 4) {
                    Image(systemName: controller.batteryStatus.symbolName)
                        .font(.caption)
                        .foregroundColor(batteryTintColor)
                    Text(controller.batteryStatus.summaryText)
                        .font(.caption.monospacedDigit())
                        .foregroundColor(.secondary)
                }

                Button {
                    controller.refreshSystemStates(isInitialLaunch: false)
                } label: {
                    Image(systemName: "arrow.clockwise")
                        .font(.caption)
                }
                .buttonStyle(.borderless)
                .help("시스템 및 배터리 상태 새로고침")
            }

            Button {
                controller.sleepDisplayNow()
            } label: {
                HStack {
                    Image(systemName: "display")
                    Text("지금 화면만 끄기")
                    Spacer()
                    Text("시스템 유지")
                        .font(.caption2)
                        .foregroundColor(.secondary)
                }
                .frame(maxWidth: .infinity)
            }
            .buttonStyle(.bordered)
            .controlSize(.regular)

            if controller.isAwakeActive {
                HStack(alignment: .top, spacing: 6) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .font(.caption)
                        .foregroundColor(.orange)
                    Text("덮개를 닫은 상태로 가방·파우치에 보관하면 통풍이 막혀 발열이 발생할 수 있습니다.")
                        .font(.caption2)
                        .foregroundColor(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(8)
                .background(Color.orange.opacity(0.1))
                .cornerRadius(6)
            }
        }
        .padding(12)
        .background(Color(NSColor.controlBackgroundColor))
        .cornerRadius(10)
        .overlay(
            RoundedRectangle(cornerRadius: 10)
                .stroke(Color.primary.opacity(0.08), lineWidth: 1)
        )
    }

    // MARK: - Active Countdown Banner

    private func activeCountdownBanner(endDate: Date) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline) {
                Label("자동 해제까지 남은 시간", systemImage: "timer")
                    .font(.caption.weight(.semibold))
                    .foregroundColor(.accentColor)
                Spacer()
                Text("\(formattedClockTime(endDate)) 해제")
                    .font(.caption2.monospacedDigit())
                    .foregroundColor(.secondary)
            }

            Text(TimeFormatting.formatDetailedCountdown(seconds: controller.remainingSeconds))
                .font(.system(size: 24, weight: .bold, design: .rounded).monospacedDigit())
                .frame(maxWidth: .infinity, alignment: .center)

            HStack(spacing: 6) {
                Button("+30분") {
                    controller.extendTimer(byMinutes: 30)
                }
                .buttonStyle(.bordered)
                .controlSize(.small)

                Button("+1시간") {
                    controller.extendTimer(byMinutes: 60)
                }
                .buttonStyle(.bordered)
                .controlSize(.small)

                Spacer()

                Button {
                    controller.clearTimerToIndefinite()
                } label: {
                    Label("무기한 전환", systemImage: "infinity")
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
            }
        }
        .padding(10)
        .background(Color.accentColor.opacity(0.09))
        .cornerRadius(10)
        .overlay(
            RoundedRectangle(cornerRadius: 10)
                .stroke(Color.accentColor.opacity(0.25), lineWidth: 1)
        )
    }

    // MARK: - Status Banner

    private func statusBannerView(message: String, isError: Bool) -> some View {
        HStack(alignment: .top, spacing: 6) {
            Image(systemName: isError ? "exclamationmark.circle.fill" : "info.circle.fill")
                .font(.caption)
                .foregroundColor(isError ? .red : .blue)
            Text(message)
                .font(.caption)
                .foregroundColor(.primary)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 4)
            Button {
                controller.clearBanner()
            } label: {
                Image(systemName: "xmark")
                    .font(.caption2)
                    .foregroundColor(.secondary)
            }
            .buttonStyle(.plain)
        }
        .padding(9)
        .background((isError ? Color.red : Color.blue).opacity(0.1))
        .cornerRadius(8)
    }

    // MARK: - System & Permissions DisclosureGroup

    private var systemAndPermissionSection: some View {
        DisclosureGroup(isExpanded: $isSystemExpanded) {
            VStack(alignment: .leading, spacing: 10) {
                // Login Item
                VStack(alignment: .leading, spacing: 4) {
                    Toggle("로그인 시 자동 실행", isOn: loginItemBinding)
                        .toggleStyle(.switch)
                        .controlSize(.small)

                    HStack(spacing: 6) {
                        Text(controller.loginItemState.statusText)
                            .font(.caption2)
                            .foregroundColor(.secondary)
                        Spacer()
                        if controller.loginItemState == .requiresApproval {
                            Button("시스템 설정 열기") {
                                controller.openLoginItemsSettings()
                            }
                            .buttonStyle(.link)
                            .font(.caption2)
                        }
                    }

                    if !controller.isInstalledInApplications {
                        Text("안내: 자동 실행을 등록하려면 LidAwake.app을 /Applications 폴더로 이동해 실행하세요.")
                            .font(.caption2)
                            .foregroundColor(.orange)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }

                Divider()

                // Passwordless sudoers setup
                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Label("비밀번호 없이 토글 권한", systemImage: controller.passwordlessSudoEnabled ? "checkmark.shield.fill" : "lock.shield")
                            .font(.caption.weight(.medium))
                            .foregroundColor(controller.passwordlessSudoEnabled ? .green : .primary)
                        Spacer()
                        Text(controller.passwordlessSudoEnabled ? "설정됨" : "미설정")
                            .font(.caption2.weight(.semibold))
                            .foregroundColor(controller.passwordlessSudoEnabled ? .green : .orange)
                    }

                    Text("/etc/sudoers.d/lidawake에 pmset disablesleep 0/1 명령만 허용합니다. 덮개 닫힘 상태의 자동 해제(배터리 차단/타이머)를 위해 권장됩니다.")
                        .font(.caption2)
                        .foregroundColor(.secondary)
                        .fixedSize(horizontal: false, vertical: true)

                    HStack(spacing: 8) {
                        if controller.passwordlessSudoEnabled {
                            Button("권한 해제") {
                                controller.removePasswordlessSudo()
                            }
                            .buttonStyle(.bordered)
                            .controlSize(.small)
                        } else {
                            Button("1회 권한 설정") {
                                controller.installPasswordlessSudo()
                            }
                            .buttonStyle(.borderedProminent)
                            .controlSize(.small)
                        }
                    }
                }
            }
            .padding(.top, 8)
        } label: {
            HStack {
                Label("시스템 및 권한 설정", systemImage: "gearshape")
                    .font(.subheadline.weight(.semibold))
                Spacer()
                if !controller.passwordlessSudoEnabled {
                    Text("권한 권장")
                        .font(.caption2)
                        .foregroundColor(.orange)
                }
            }
        }
        .padding(10)
        .background(Color(NSColor.controlBackgroundColor))
        .cornerRadius(10)
        .overlay(
            RoundedRectangle(cornerRadius: 10)
                .stroke(Color.primary.opacity(0.08), lineWidth: 1)
        )
    }

    // MARK: - Footer

    private var footerBar: some View {
        HStack {
            Text("LidAwake v1.0")
                .font(.caption2)
                .foregroundColor(.secondary)
            Spacer()
            Button {
                controller.requestQuit()
            } label: {
                Label("앱 종료 (안전 원복)", systemImage: "power")
                    .font(.caption)
            }
            .buttonStyle(.bordered)
            .controlSize(.small)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
    }

    // MARK: - Computed Helpers

    private var sleepDisabledLabel: String {
        switch controller.systemSleepDisabled {
        case .some(true): return "1"
        case .some(false): return "0"
        case .none: return "-"
        }
    }

    private var sleepDisabledIndicatorColor: Color {
        switch controller.systemSleepDisabled {
        case .some(true): return .green
        case .some(false): return .gray
        case .none: return .orange
        }
    }

    private var batteryTintColor: Color {
        guard controller.batteryStatus.hasBattery else { return .secondary }
        if !controller.batteryStatus.isOnBatteryPower {
            return .green
        }
        if controller.batteryStatus.percentage <= settings.cutoffPercentInt {
            return .red
        }
        if controller.batteryStatus.percentage <= settings.preWarningThresholdPercent {
            return .orange
        }
        return .primary
    }

    private func formattedClockTime(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "ko_KR")
        formatter.dateFormat = "HH:mm"
        return formatter.string(from: date)
    }
}
