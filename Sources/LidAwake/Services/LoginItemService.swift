import Foundation
import ServiceManagement
import LidAwakeCore

enum LoginItemState: Equatable {
    case enabled
    case disabled
    case requiresApproval
    case unavailable(String)

    var isEnabled: Bool {
        self == .enabled
    }

    var statusText: String {
        switch self {
        case .enabled:
            return L10n.tr(en: "Launch at login enabled", ko: "로그인 시 자동 실행 켜짐")
        case .disabled:
            return L10n.tr(en: "Disabled", ko: "사용 안 함")
        case .requiresApproval:
            return L10n.tr(en: "Approval required in System Settings", ko: "시스템 설정에서 허용 필요")
        case .unavailable(let reason):
            return reason
        }
    }
}

/// Manages macOS Launch-at-Login registration via `SMAppService.mainApp`.
final class LoginItemService {
    var isInstalledInApplications: Bool {
        let path = Bundle.main.bundleURL.standardizedFileURL.path
        let userApps = FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Applications")
            .standardizedFileURL.path
        return path.hasPrefix("/Applications/") || path.hasPrefix("\(userApps)/")
    }

    var isAppBundle: Bool {
        Bundle.main.bundleURL.pathExtension == "app"
    }

    func currentState() -> LoginItemState {
        guard isAppBundle else {
            return .unavailable(L10n.tr(
                en: "Must be launched from a .app bundle",
                ko: ".app 번들로 실행해야 합니다"
            ))
        }

        switch SMAppService.mainApp.status {
        case .enabled:
            return .enabled
        case .notRegistered:
            return .disabled
        case .requiresApproval:
            return .requiresApproval
        case .notFound:
            return .unavailable(L10n.tr(
                en: "Move LidAwake.app to /Applications first",
                ko: "/Applications 폴더로 이동 후 설정하세요"
            ))
        @unknown default:
            return .disabled
        }
    }

    func setEnabled(_ enabled: Bool) -> Result<LoginItemState, Error> {
        guard isAppBundle else {
            return .failure(NSError(
                domain: "com.lederycore.lidawake.loginitem",
                code: 1,
                userInfo: [
                    NSLocalizedDescriptionKey: L10n.tr(
                        en: "To enable Launch at Login, copy the built LidAwake.app to /Applications and launch it from there.",
                        ko: "자동 실행 등록은 빌드된 LidAwake.app을 /Applications 폴더에 복사한 뒤 실행해 주세요."
                    )
                ]
            ))
        }

        do {
            if enabled {
                try SMAppService.mainApp.register()
            } else {
                try SMAppService.mainApp.unregister()
            }
            return .success(currentState())
        } catch {
            var message = error.localizedDescription
            if !isInstalledInApplications {
                message = L10n.tr(
                    en: "Could not register Launch at Login. Move LidAwake.app to /Applications and try again.",
                    ko: "자동 실행을 등록할 수 없습니다. LidAwake.app을 /Applications 폴더로 이동한 뒤 다시 시도해 주세요."
                )
            }
            return .failure(NSError(
                domain: "com.lederycore.lidawake.loginitem",
                code: 2,
                userInfo: [NSLocalizedDescriptionKey: message]
            ))
        }
    }

    func openSystemSettings() {
        SMAppService.openSystemSettingsLoginItems()
    }
}
