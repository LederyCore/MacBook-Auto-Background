import SwiftUI

struct SafetySectionView: View {
    @ObservedObject var controller: AppController
    @ObservedObject var settings: AppSettings

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Label("배터리 안전 차단", systemImage: "battery.25")
                    .font(.subheadline.weight(.semibold))
                Spacer()
                Toggle("", isOn: $settings.batteryCutoffEnabled)
                    .labelsHidden()
                    .toggleStyle(.switch)
                    .controlSize(.small)
            }

            if settings.batteryCutoffEnabled {
                VStack(alignment: .leading, spacing: 4) {
                    HStack {
                        Text("자동 해제 기준치 (배터리 사용 시)")
                            .font(.caption)
                            .foregroundColor(.secondary)
                        Spacer()
                        Text("\(settings.cutoffPercentInt)% 이하")
                            .font(.caption.weight(.semibold).monospacedDigit())
                            .foregroundColor(.red)
                    }

                    Slider(value: $settings.batteryCutoffPercent, in: 5...50, step: 5)
                        .controlSize(.small)

                    HStack {
                        Text("5%")
                        Spacer()
                        Text("25%")
                        Spacer()
                        Text("50%")
                    }
                    .font(.caption2.monospacedDigit())
                    .foregroundColor(.secondary)
                }

                Divider()

                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Toggle("차단 전 사전 경고 알림", isOn: $settings.preWarningEnabled)
                            .toggleStyle(.checkbox)
                            .font(.caption)
                        Spacer()
                        if settings.preWarningEnabled {
                            Text("\(settings.preWarningThresholdPercent)% 이하")
                                .font(.caption2.weight(.semibold).monospacedDigit())
                                .foregroundColor(.orange)
                        }
                    }

                    if settings.preWarningEnabled {
                        HStack(spacing: 6) {
                            Text("사전 경고 여유:")
                                .font(.caption2)
                                .foregroundColor(.secondary)

                            Picker("", selection: $settings.preWarningOffset) {
                                Text("+5%").tag(5.0)
                                Text("+10%").tag(10.0)
                                Text("+15%").tag(15.0)
                            }
                            .pickerStyle(.segmented)
                            .labelsHidden()
                            .controlSize(.small)
                        }
                    }
                }
            } else {
                Text("배터리 자동 차단이 꺼져 있습니다. 전원 미연결 시 완전 방전에 주의하세요.")
                    .font(.caption2)
                    .foregroundColor(.orange)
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
}
