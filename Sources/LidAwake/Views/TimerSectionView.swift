import SwiftUI
import LidAwakeCore

struct TimerSectionView: View {
    @ObservedObject var controller: AppController
    @ObservedObject var settings: AppSettings

    @State private var draftHours: Int = 0
    @State private var draftMinutes: Int = 45

    private let columns = [
        GridItem(.flexible(), spacing: 6),
        GridItem(.flexible(), spacing: 6),
        GridItem(.flexible(), spacing: 6)
    ]

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Label(
                    L10n.tr(en: "Duration (Auto-Disable)", ko: "유지 시간 (자동 해제)"),
                    systemImage: "clock"
                )
                .font(.subheadline.weight(.semibold))
                Spacer()
                Text(selectedSummaryText)
                    .font(.caption)
                    .foregroundColor(.secondary)
            }

            LazyVGrid(columns: columns, spacing: 6) {
                ForEach(TimerPreset.allCases) { preset in
                    let isSelected = settings.selectedTimerPreset == preset
                    Button {
                        if preset == .custom {
                            draftHours = settings.customTimerHours
                            draftMinutes = settings.customTimerMinutes
                        }
                        controller.selectTimerPreset(preset)
                    } label: {
                        Text(preset.title)
                            .font(.caption.weight(isSelected ? .semibold : .regular))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 5)
                    }
                    .buttonStyle(.plain)
                    .background(isSelected ? Color.accentColor : Color.primary.opacity(0.06))
                    .foregroundColor(isSelected ? .white : .primary)
                    .cornerRadius(6)
                }
            }

            if settings.selectedTimerPreset == .custom {
                HStack(spacing: 8) {
                    Stepper(value: $draftHours, in: 0...23) {
                        Text(L10n.tr(en: "\(draftHours)h", ko: "\(draftHours)시간"))
                            .font(.caption.monospacedDigit())
                    }
                    .controlSize(.small)

                    Stepper(value: $draftMinutes, in: 0...59, step: 1) {
                        Text(L10n.tr(en: "\(draftMinutes)m", ko: "\(draftMinutes)분"))
                            .font(.caption.monospacedDigit())
                    }
                    .controlSize(.small)

                    Button(L10n.tr(en: "Apply", ko: "적용")) {
                        controller.applyCustomTimerDuration(hours: draftHours, minutes: draftMinutes)
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.small)
                }
                .padding(.top, 2)
            }

            Toggle(
                L10n.tr(
                    en: "Show remaining time next to menu bar icon",
                    ko: "메뉴 막대 아이콘 옆에 남은 시간 표시"
                ),
                isOn: $settings.showCountdownInMenuBar
            )
            .toggleStyle(.checkbox)
            .font(.caption)
            .foregroundColor(.secondary)
        }
        .padding(10)
        .background(Color(NSColor.controlBackgroundColor))
        .cornerRadius(10)
        .overlay(
            RoundedRectangle(cornerRadius: 10)
                .stroke(Color.primary.opacity(0.08), lineWidth: 1)
        )
        .onAppear {
            draftHours = settings.customTimerHours
            draftMinutes = settings.customTimerMinutes
        }
    }

    private var selectedSummaryText: String {
        if settings.selectedTimerPreset == .custom {
            return TimeFormatting.formatDurationMinutes(settings.totalCustomMinutes)
        }
        return settings.selectedTimerPreset.title
    }
}
