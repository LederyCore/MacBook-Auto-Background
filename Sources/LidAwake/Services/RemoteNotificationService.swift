import Foundation
import LidAwakeCore

/// Sends remote alert notifications concurrently to Discord Webhook, ntfy (iPhone push),
/// and Telegram Bot API with a strict timeout so sleep restoration is never stalled.
final class RemoteNotificationService: Sendable {
    private let session: URLSession

    init(requestTimeout: TimeInterval = 4.0) {
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = requestTimeout
        config.timeoutIntervalForResource = requestTimeout + 0.5
        config.waitsForConnectivity = false
        config.requestCachePolicy = .reloadIgnoringLocalCacheData
        self.session = URLSession(configuration: config)
    }

    /// Sends notifications to all enabled channels concurrently, bounded by `hardTimeoutSeconds`.
    func sendAll(
        payload: AlertPayload,
        config: RemoteChannelConfig,
        hardTimeoutSeconds: TimeInterval = 4.5
    ) async -> [ChannelSendResult] {
        var targets: [NotificationChannel] = []
        if config.discordEnabled { targets.append(.discord) }
        if config.ntfyEnabled { targets.append(.ntfy) }
        if config.telegramEnabled { targets.append(.telegram) }

        guard !targets.isEmpty else { return [] }

        return await withTaskGroup(of: [ChannelSendResult]?.self) { outerGroup in
            outerGroup.addTask { [weak self] in
                guard let self else { return [] }
                return await withTaskGroup(of: ChannelSendResult.self) { innerGroup in
                    for channel in targets {
                        innerGroup.addTask {
                            await self.send(channel: channel, payload: payload, config: config)
                        }
                    }

                    var results: [ChannelSendResult] = []
                    for await result in innerGroup {
                        results.append(result)
                    }
                    return results.sorted { $0.channel.rawValue < $1.channel.rawValue }
                }
            }

            outerGroup.addTask {
                let nanos = UInt64(max(0.5, hardTimeoutSeconds) * 1_000_000_000)
                try? await Task.sleep(nanoseconds: nanos)
                return nil
            }

            let firstFinished = await outerGroup.next() ?? nil
            outerGroup.cancelAll()

            if let results = firstFinished {
                return results
            }
            let timeoutStr = String(format: "%.1f", hardTimeoutSeconds)
            return targets.map {
                ChannelSendResult(
                    channel: $0,
                    success: false,
                    message: L10n.tr(
                        en: "Timed out after \(timeoutStr)s",
                        ko: "전송 시간 초과 (\(timeoutStr)초)"
                    )
                )
            }
        }
    }

    private func send(
        channel: NotificationChannel,
        payload: AlertPayload,
        config: RemoteChannelConfig
    ) async -> ChannelSendResult {
        switch channel {
        case .discord:
            return await sendDiscord(payload: payload, webhookURLString: config.discordWebhookURL)
        case .ntfy:
            return await sendNtfy(
                payload: payload,
                topicURLString: config.ntfyTopicURL,
                accessToken: config.ntfyAccessToken
            )
        case .telegram:
            return await sendTelegram(
                payload: payload,
                botToken: config.telegramBotToken,
                chatID: config.telegramChatID
            )
        }
    }

    // MARK: - Discord Webhook

    private func sendDiscord(payload: AlertPayload, webhookURLString: String) async -> ChannelSendResult {
        let trimmed = webhookURLString.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let url = URL(string: trimmed),
              let scheme = url.scheme?.lowercased(),
              scheme == "https" else {
            return ChannelSendResult(
                channel: .discord,
                success: false,
                message: L10n.tr(
                    en: "A valid HTTPS Webhook URL is required.",
                    ko: "올바른 HTTPS Webhook URL이 필요합니다."
                )
            )
        }

        let batteryFieldValue = payload.batteryPercentage.map { "\($0)%" }
            ?? L10n.tr(en: "No Battery", ko: "배터리 없음")
        let bodyDict: [String: Any] = [
            "username": "LidAwake",
            "embeds": [
                [
                    "title": payload.event.title,
                    "description": payload.detailMessage,
                    "color": payload.event.discordColor,
                    "fields": [
                        ["name": L10n.tr(en: "Device", ko: "기기"), "value": payload.deviceName, "inline": true],
                        ["name": L10n.tr(en: "Battery", ko: "배터리"), "value": batteryFieldValue, "inline": true],
                        ["name": L10n.tr(en: "Power", ko: "전원 상태"), "value": payload.powerStateText, "inline": true],
                        ["name": L10n.tr(en: "Time", ko: "발생 시각"), "value": payload.formattedTimestamp, "inline": false]
                    ],
                    "timestamp": payload.isoTimestamp
                ]
            ]
        ]

        guard let jsonData = try? JSONSerialization.data(withJSONObject: bodyDict) else {
            return ChannelSendResult(
                channel: .discord,
                success: false,
                message: L10n.tr(en: "Failed to encode payload", ko: "요청 데이터 인코딩 실패")
            )
        }

        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json; charset=utf-8", forHTTPHeaderField: "Content-Type")
        request.httpBody = jsonData

        return await execute(request: request, channel: .discord)
    }

    // MARK: - ntfy (iPhone Push)

    private func sendNtfy(
        payload: AlertPayload,
        topicURLString: String,
        accessToken: String
    ) async -> ChannelSendResult {
        let trimmed = topicURLString.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let url = URL(string: trimmed),
              let scheme = url.scheme?.lowercased(),
              (scheme == "https" || scheme == "http"),
              url.host != nil else {
            return ChannelSendResult(
                channel: .ntfy,
                success: false,
                message: L10n.tr(
                    en: "A valid ntfy topic URL is required.",
                    ko: "올바른 ntfy 토픽 URL이 필요합니다."
                )
            )
        }

        let deviceLabel = L10n.tr(en: "Device", ko: "기기")
        let batteryLabel = L10n.tr(en: "Battery", ko: "배터리")
        let timeLabel = L10n.tr(en: "Time", ko: "시각")

        let messageBody = """
        \(payload.detailMessage)
        \(deviceLabel): \(payload.deviceName)
        \(batteryLabel): \(payload.batterySummary)
        \(timeLabel): \(payload.formattedTimestamp)
        """

        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("text/plain; charset=utf-8", forHTTPHeaderField: "Content-Type")
        request.setValue(NtfyHeaderEncoder.encodeHeaderValue(payload.event.title), forHTTPHeaderField: "Title")
        request.setValue(payload.event.ntfyPriority, forHTTPHeaderField: "Priority")
        request.setValue(payload.event.ntfyTags, forHTTPHeaderField: "Tags")

        let trimmedToken = accessToken.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmedToken.isEmpty {
            request.setValue("Bearer \(trimmedToken)", forHTTPHeaderField: "Authorization")
        }

        request.httpBody = Data(messageBody.utf8)

        return await execute(request: request, channel: .ntfy)
    }

    // MARK: - Telegram Bot API

    private func sendTelegram(
        payload: AlertPayload,
        botToken: String,
        chatID: String
    ) async -> ChannelSendResult {
        let trimmedToken = botToken.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedChatID = chatID.trimmingCharacters(in: .whitespacesAndNewlines)

        guard !trimmedToken.isEmpty, !trimmedChatID.isEmpty else {
            return ChannelSendResult(
                channel: .telegram,
                success: false,
                message: L10n.tr(
                    en: "Please enter both Bot Token and Chat ID.",
                    ko: "Bot Token과 Chat ID를 모두 입력해 주세요."
                )
            )
        }

        guard let url = URL(string: "https://api.telegram.org/bot\(trimmedToken)/sendMessage") else {
            return ChannelSendResult(
                channel: .telegram,
                success: false,
                message: L10n.tr(
                    en: "Invalid Bot Token format.",
                    ko: "Bot Token 형식이 올바르지 않습니다."
                )
            )
        }

        let deviceLabel = L10n.tr(en: "Device", ko: "기기")
        let batteryLabel = L10n.tr(en: "Battery", ko: "배터리")
        let timeLabel = L10n.tr(en: "Time", ko: "시각")

        let text = """
        <b>\(escapeHTML(payload.event.title))</b>
        \(escapeHTML(payload.detailMessage))

        • \(deviceLabel): \(escapeHTML(payload.deviceName))
        • \(batteryLabel): \(escapeHTML(payload.batterySummary))
        • \(timeLabel): \(escapeHTML(payload.formattedTimestamp))
        """

        let bodyDict: [String: Any] = [
            "chat_id": trimmedChatID,
            "text": text,
            "parse_mode": "HTML"
        ]

        guard let jsonData = try? JSONSerialization.data(withJSONObject: bodyDict) else {
            return ChannelSendResult(
                channel: .telegram,
                success: false,
                message: L10n.tr(en: "Failed to encode payload", ko: "요청 데이터 인코딩 실패")
            )
        }

        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json; charset=utf-8", forHTTPHeaderField: "Content-Type")
        request.httpBody = jsonData

        return await execute(request: request, channel: .telegram)
    }

    // MARK: - HTTP Execution

    private func execute(request: URLRequest, channel: NotificationChannel) async -> ChannelSendResult {
        do {
            let (_, response) = try await session.data(for: request)
            guard let httpResponse = response as? HTTPURLResponse else {
                return ChannelSendResult(
                    channel: channel,
                    success: false,
                    message: L10n.tr(en: "Invalid response format", ko: "응답 형식 오류")
                )
            }
            if (200...299).contains(httpResponse.statusCode) {
                return ChannelSendResult(
                    channel: channel,
                    success: true,
                    message: L10n.tr(
                        en: "Sent (HTTP \(httpResponse.statusCode))",
                        ko: "전송 성공 (HTTP \(httpResponse.statusCode))"
                    )
                )
            }
            return ChannelSendResult(
                channel: channel,
                success: false,
                message: L10n.tr(
                    en: "Failed (HTTP \(httpResponse.statusCode))",
                    ko: "전송 실패 (HTTP \(httpResponse.statusCode))"
                )
            )
        } catch {
            return ChannelSendResult(
                channel: channel,
                success: false,
                message: L10n.tr(
                    en: "Network error: \(error.localizedDescription)",
                    ko: "네트워크 오류: \(error.localizedDescription)"
                )
            )
        }
    }

    private func escapeHTML(_ input: String) -> String {
        input
            .replacingOccurrences(of: "&", with: "&amp;")
            .replacingOccurrences(of: "<", with: "&lt;")
            .replacingOccurrences(of: ">", with: "&gt;")
    }
}
