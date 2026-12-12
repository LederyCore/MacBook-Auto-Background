import SwiftUI
import LidAwakeCore

struct RemoteNotificationSettingsView: View {
    @ObservedObject var controller: AppController
    @ObservedObject var settings: AppSettings

    @State private var revealSecrets: Bool = false

    var body: some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    eventTriggerCard
                    discordCard
                    ntfyCard
                    telegramCard

                    if !controller.lastTestResults.isEmpty {
                        testResultsCard
                    }
                }
                .padding(16)
            }

            Divider()

            HStack(spacing: 10) {
                Toggle(L10n.tr(en: "Show URLs / Tokens", ko: "토큰/URL 표시"), isOn: $revealSecrets)
                    .toggleStyle(.checkbox)
                    .font(.caption)

                Spacer()

                if let savedNotice = controller.remoteSecretsSavedNotice {
                    Text(savedNotice)
                        .font(.caption)
                        .foregroundColor(.green)
                }

                Button(L10n.tr(en: "Save to Keychain", ko: "Keychain 저장")) {
                    controller.saveRemoteSecrets()
                }
                .buttonStyle(.bordered)

                Button {
                    controller.sendTestNotification()
                } label: {
                    if controller.isSendingTestNotification {
                        HStack(spacing: 6) {
                            ProgressView()
                                .controlSize(.small)
                            Text(L10n.tr(en: "Sending...", ko: "전송 중..."))
                        }
                    } else {
                        Label(
                            L10n.tr(en: "Send Test Notification", ko: "테스트 알림 보내기"),
                            systemImage: "paperplane.fill"
                        )
                    }
                }
                .buttonStyle(.borderedProminent)
                .disabled(controller.isSendingTestNotification)
            }
            .padding(14)
        }
        .frame(width: 460, height: 560)
    }

    // MARK: - Event Triggers

    private var eventTriggerCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Label(
                    L10n.tr(en: "Notification Triggers", ko: "원격 알림 발송 조건"),
                    systemImage: "bell.badge.fill"
                )
                .font(.headline)
                Spacer()
                Toggle(L10n.tr(en: "Enable All", ko: "전체 사용"), isOn: $settings.remoteNotificationsEnabled)
                    .toggleStyle(.switch)
                    .controlSize(.small)
            }

            Text(L10n.tr(
                en: "On battery cutoff, LidAwake sends alerts first (up to 4.5s timeout) before restoring SleepDisabled to 0 so messages go out before network sleep.",
                ko: "배터리 차단 시 네트워크가 끊기기 전(최대 4.5초 대기) 알림을 먼저 전송한 뒤 SleepDisabled를 0으로 원복합니다."
            ))
            .font(.caption)
            .foregroundColor(.secondary)

            HStack(spacing: 14) {
                Toggle(L10n.tr(en: "Pre-Warning", ko: "배터리 사전 경고"), isOn: $settings.notifyOnPreWarning)
                Toggle(L10n.tr(en: "Battery Cutoff", ko: "배터리 안전 차단"), isOn: $settings.notifyOnBatteryCutoff)
                Toggle(L10n.tr(en: "Timer Expired", ko: "타이머 만료"), isOn: $settings.notifyOnTimerExpired)
            }
            .toggleStyle(.checkbox)
            .font(.caption)
            .disabled(!settings.remoteNotificationsEnabled)
        }
        .padding(12)
        .background(Color(NSColor.controlBackgroundColor))
        .cornerRadius(10)
        .overlay(
            RoundedRectangle(cornerRadius: 10)
                .stroke(Color.primary.opacity(0.08), lineWidth: 1)
        )
    }

    // MARK: - Discord Card

    private var discordCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("1. Discord Webhook")
                    .font(.subheadline.weight(.semibold))
                Spacer()
                Toggle("", isOn: $settings.discordEnabled)
                    .labelsHidden()
                    .toggleStyle(.switch)
                    .controlSize(.small)
            }

            secretInputField(
                label: "Webhook URL",
                placeholder: "https://discord.com/api/webhooks/...",
                text: $controller.discordWebhookURL
            )

            Text(L10n.tr(
                en: "Sends a rich Discord embed containing device name, battery %, power state, event details, and timestamp.",
                ko: "기기명, 현재 배터리 %, 전원 상태, 이벤트 내용과 발생 시각을 Discord 임베드로 전송합니다."
            ))
            .font(.caption2)
            .foregroundColor(.secondary)
        }
        .padding(12)
        .background(Color(NSColor.controlBackgroundColor))
        .cornerRadius(10)
        .overlay(
            RoundedRectangle(cornerRadius: 10)
                .stroke(Color.primary.opacity(0.08), lineWidth: 1)
        )
    }

    // MARK: - ntfy Card

    private var ntfyCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(L10n.tr(
                    en: "2. iPhone Push (ntfy.sh / Self-Hosted)",
                    ko: "2. 아이폰 푸시 알림 (ntfy.sh / 자체 서버)"
                ))
                .font(.subheadline.weight(.semibold))
                Spacer()
                Toggle("", isOn: $settings.ntfyEnabled)
                    .labelsHidden()
                    .toggleStyle(.switch)
                    .controlSize(.small)
            }

            secretInputField(
                label: L10n.tr(en: "Topic URL", ko: "토픽 URL"),
                placeholder: "https://ntfy.sh/my-secret-macbook-topic",
                text: $controller.ntfyTopicURL
            )

            secretInputField(
                label: L10n.tr(en: "Access Token (Optional)", ko: "액세스 토큰 (선택)"),
                placeholder: L10n.tr(
                    en: "tk_... (for private topics or self-hosted servers)",
                    ko: "tk_... (비공개 토픽/서버 사용 시 입력)"
                ),
                text: $controller.ntfyAccessToken
            )

            Text(L10n.tr(
                en: "Subscribe to the same topic in the iPhone ntfy app to receive immediate Priority: high push notifications on battery alerts.",
                ko: "아이폰 ntfy 앱에서 동일 토픽을 구독하면 배터리 경고/차단 시 Priority: high 푸시를 즉시 수신합니다."
            ))
            .font(.caption2)
            .foregroundColor(.secondary)
        }
        .padding(12)
        .background(Color(NSColor.controlBackgroundColor))
        .cornerRadius(10)
        .overlay(
            RoundedRectangle(cornerRadius: 10)
                .stroke(Color.primary.opacity(0.08), lineWidth: 1)
        )
    }

    // MARK: - Telegram Card

    private var telegramCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(L10n.tr(
                    en: "3. Telegram Bot API (Optional)",
                    ko: "3. Telegram Bot API (확장 옵션)"
                ))
                .font(.subheadline.weight(.semibold))
                Spacer()
                Toggle("", isOn: $settings.telegramEnabled)
                    .labelsHidden()
                    .toggleStyle(.switch)
                    .controlSize(.small)
            }

            secretInputField(
                label: "Bot Token",
                placeholder: "123456789:AAH...",
                text: $controller.telegramBotToken
            )

            secretInputField(
                label: "Chat ID",
                placeholder: L10n.tr(
                    en: "Your numeric user or group chat ID",
                    ko: "본인 또는 알림방 숫자 ID"
                ),
                text: $controller.telegramChatID
            )

            Text(L10n.tr(
                en: "Uses pure HTTPS requests for reliable background delivery even when the MacBook lid is closed.",
                ko: "순수 HTTPS 요청으로 동작해 덮개가 닫힌 백그라운드 상태에서도 안정적으로 알림을 전송합니다."
            ))
            .font(.caption2)
            .foregroundColor(.secondary)
        }
        .padding(12)
        .background(Color(NSColor.controlBackgroundColor))
        .cornerRadius(10)
        .overlay(
            RoundedRectangle(cornerRadius: 10)
                .stroke(Color.primary.opacity(0.08), lineWidth: 1)
        )
    }

    // MARK: - Test Results

    private var testResultsCard: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(L10n.tr(en: "Latest Test Results", ko: "최근 테스트 발송 결과"))
                .font(.caption.weight(.semibold))
                .foregroundColor(.secondary)

            ForEach(controller.lastTestResults) { result in
                HStack(alignment: .top, spacing: 6) {
                    Image(systemName: result.success ? "checkmark.circle.fill" : "xmark.circle.fill")
                        .foregroundColor(result.success ? .green : .red)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(result.channel.displayName)
                            .font(.caption.weight(.semibold))
                        Text(result.message)
                            .font(.caption2)
                            .foregroundColor(.secondary)
                    }
                    Spacer()
                }
            }
        }
        .padding(10)
        .background(Color.primary.opacity(0.04))
        .cornerRadius(8)
    }

    // MARK: - Input Helper

    @ViewBuilder
    private func secretInputField(label: String, placeholder: String, text: Binding<String>) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(label)
                .font(.caption)
                .foregroundColor(.secondary)
            if revealSecrets {
                TextField(placeholder, text: text)
                    .textFieldStyle(.roundedBorder)
                    .font(.caption.monospaced())
            } else {
                SecureField(placeholder, text: text)
                    .textFieldStyle(.roundedBorder)
                    .font(.caption.monospaced())
            }
        }
    }
}
