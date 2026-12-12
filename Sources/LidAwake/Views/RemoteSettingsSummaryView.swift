import SwiftUI
import LidAwakeCore

struct RemoteSettingsSummaryView: View {
    @ObservedObject var controller: AppController
    @ObservedObject var settings: AppSettings
    @Binding var isExpanded: Bool

    var body: some View {
        DisclosureGroup(isExpanded: $isExpanded) {
            VStack(alignment: .leading, spacing: 8) {
                Toggle(
                    L10n.tr(en: "Enable Remote Notifications", ko: "원격 알림 사용"),
                    isOn: $settings.remoteNotificationsEnabled
                )
                .toggleStyle(.switch)
                .controlSize(.small)

                HStack(spacing: 8) {
                    channelChip(name: "Discord", active: settings.discordEnabled && !controller.discordWebhookURL.isEmpty)
                    channelChip(name: "ntfy", active: settings.ntfyEnabled && !controller.ntfyTopicURL.isEmpty)
                    channelChip(name: "Telegram", active: settings.telegramEnabled && !controller.telegramBotToken.isEmpty && !controller.telegramChatID.isEmpty)
                }

                HStack(spacing: 8) {
                    Button {
                        controller.openRemoteSettings()
                    } label: {
                        Label(
                            L10n.tr(en: "Configure Channels...", ko: "채널 상세 설정..."),
                            systemImage: "slider.horizontal.3"
                        )
                        .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)

                    Button {
                        controller.sendTestNotification()
                    } label: {
                        if controller.isSendingTestNotification {
                            ProgressView()
                                .controlSize(.mini)
                                .frame(maxWidth: .infinity)
                        } else {
                            Label(
                                L10n.tr(en: "Send Test", ko: "테스트 발송"),
                                systemImage: "paperplane.fill"
                            )
                            .frame(maxWidth: .infinity)
                        }
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.small)
                    .disabled(controller.isSendingTestNotification || !settings.hasAnyRemoteChannelEnabled)
                }

                if !controller.lastTestResults.isEmpty {
                    VStack(alignment: .leading, spacing: 4) {
                        ForEach(controller.lastTestResults) { result in
                            HStack(spacing: 5) {
                                Image(systemName: result.success ? "checkmark.circle.fill" : "xmark.circle.fill")
                                    .font(.caption2)
                                    .foregroundColor(result.success ? .green : .red)
                                Text("\(result.channel.displayName): \(result.message)")
                                    .font(.caption2)
                                    .foregroundColor(.secondary)
                                    .lineLimit(2)
                            }
                        }
                    }
                    .padding(6)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Color.primary.opacity(0.04))
                    .cornerRadius(6)
                }
            }
            .padding(.top, 8)
        } label: {
            HStack {
                Label(
                    L10n.tr(en: "Remote Alerts (iPhone / Discord)", ko: "원격 알림 (iPhone / Discord)"),
                    systemImage: "bell.badge.fill"
                )
                .font(.subheadline.weight(.semibold))
                Spacer()
                Text(summaryBadgeText)
                    .font(.caption2)
                    .foregroundColor(activeChannelCount > 0 ? .green : .secondary)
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

    private func channelChip(name: String, active: Bool) -> some View {
        HStack(spacing: 4) {
            Circle()
                .fill(active ? Color.green : Color.gray.opacity(0.4))
                .frame(width: 6, height: 6)
            Text(name)
                .font(.caption2)
                .foregroundColor(active ? .primary : .secondary)
        }
        .padding(.horizontal, 7)
        .padding(.vertical, 3)
        .background(Color.primary.opacity(0.05))
        .cornerRadius(5)
    }

    private var activeChannelCount: Int {
        guard settings.remoteNotificationsEnabled else { return 0 }
        var count = 0
        if settings.discordEnabled && !controller.discordWebhookURL.isEmpty { count += 1 }
        if settings.ntfyEnabled && !controller.ntfyTopicURL.isEmpty { count += 1 }
        if settings.telegramEnabled && !controller.telegramBotToken.isEmpty && !controller.telegramChatID.isEmpty { count += 1 }
        return count
    }

    private var summaryBadgeText: String {
        if !settings.remoteNotificationsEnabled {
            return L10n.tr(en: "Off", ko: "꺼짐")
        }
        return activeChannelCount > 0
            ? L10n.tr(en: "\(activeChannelCount) Active", ko: "\(activeChannelCount)개 활성")
            : L10n.tr(en: "Not Set", ko: "미설정")
    }
}
