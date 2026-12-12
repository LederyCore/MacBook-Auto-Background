import Foundation
import LidAwakeCore

enum PmsetError: LocalizedError {
    case userCancelled
    case invalidUsername
    case commandFailed(String)

    var errorDescription: String? {
        switch self {
        case .userCancelled:
            return L10n.tr(
                en: "Administrator authentication was cancelled.",
                ko: "관리자 인증이 취소되었습니다."
            )
        case .invalidUsername:
            return L10n.tr(
                en: "The current macOS username is invalid for generating a sudoers rule.",
                ko: "현재 macOS 사용자 이름이 유효하지 않아 sudoers 규칙을 생성할 수 없습니다."
            )
        case .commandFailed(let detail):
            return detail.isEmpty
                ? L10n.tr(en: "Failed to execute pmset command.", ko: "pmset 명령 실행에 실패했습니다.")
                : detail
        }
    }
}

struct ProcessResult {
    let status: Int32
    let stdout: String
    let stderr: String
}

/// Wraps `pmset` system calls and optional least-privilege `/etc/sudoers.d/lidawake` setup.
final class PmsetService: Sendable {
    private let pmsetPath = SudoersConfig.pmsetPath
    private let sudoPath = "/usr/bin/sudo"
    private let osascriptPath = "/usr/bin/osascript"

    /// Reads actual macOS `SleepDisabled` value from `pmset -g`.
    func readSleepDisabled() -> Bool? {
        let result = runProcess(executable: pmsetPath, arguments: ["-g"])
        guard result.status == 0 else { return nil }
        return PmsetParser.parseSleepDisabled(from: result.stdout)
    }

    /// Checks whether passwordless `sudo -n` is configured for both `disablesleep 0` and `1`.
    func isPasswordlessSudoConfigured() -> Bool {
        let disableCheck = runProcess(
            executable: sudoPath,
            arguments: ["-n", "-l", "--", pmsetPath, "-a", "disablesleep", "0"]
        )
        guard disableCheck.status == 0 else { return false }

        let enableCheck = runProcess(
            executable: sudoPath,
            arguments: ["-n", "-l", "--", pmsetPath, "-a", "disablesleep", "1"]
        )
        return enableCheck.status == 0
    }

    /// Applies `pmset -a disablesleep 1` or `0`.
    /// First tries passwordless `sudo -n`; falls back to macOS admin authorization prompt via `osascript`.
    func setSleepDisabled(_ disabled: Bool, allowAdminPrompt: Bool = true) throws {
        let value = disabled ? "1" : "0"

        // 1. Fast path: passwordless sudoers rule (if installed)
        let sudoResult = runProcess(
            executable: sudoPath,
            arguments: ["-n", "--", pmsetPath, "-a", "disablesleep", value]
        )
        if sudoResult.status == 0 {
            return
        }

        guard allowAdminPrompt else {
            throw PmsetError.commandFailed(sudoResult.stderr.trimmingCharacters(in: .whitespacesAndNewlines))
        }

        // 2. Fallback: native macOS administrator authorization dialog
        try runWithAdminPrivileges(shellCommand: "\(pmsetPath) -a disablesleep \(value)")
    }

    /// Immediately turns off the display while keeping the system awake.
    func sleepDisplayNow() throws {
        let result = runProcess(executable: pmsetPath, arguments: ["displaysleepnow"])
        if result.status != 0 {
            let message = result.stderr.trimmingCharacters(in: .whitespacesAndNewlines)
            throw PmsetError.commandFailed(
                message.isEmpty
                    ? L10n.tr(en: "Failed to turn off the display.", ko: "화면 끄기 명령 실행에 실패했습니다.")
                    : message
            )
        }
    }

    /// Installs a minimal, visudo-validated sudoers rule at `/etc/sudoers.d/lidawake`
    /// permitting only `pmset -a disablesleep 0` and `1` without a password.
    func installPasswordlessSudo() throws {
        let username = NSUserName()
        guard let ruleContent = SudoersConfig.ruleContent(forUsername: username) else {
            throw PmsetError.invalidUsername
        }

        let base64Rule = Data(ruleContent.utf8).base64EncodedString()
        let targetPath = SudoersConfig.filePath
        let shellScript = "umask 0277 && TMP=\"/tmp/lidawake_sudoers.$$\" && /bin/echo '\(base64Rule)' | /usr/bin/base64 -D > \"$TMP\" && /usr/sbin/chown root:wheel \"$TMP\" && /bin/chmod 0440 \"$TMP\" && /usr/sbin/visudo -cf \"$TMP\" && /bin/mkdir -p /etc/sudoers.d && /bin/mv \"$TMP\" '\(targetPath)' || { /bin/rm -f \"$TMP\"; exit 1; }"

        try runWithAdminPrivileges(shellCommand: shellScript)
    }

    /// Removes `/etc/sudoers.d/lidawake` using administrator privileges.
    func removePasswordlessSudo() throws {
        let targetPath = SudoersConfig.filePath
        try runWithAdminPrivileges(shellCommand: "/bin/rm -f '\(targetPath)'")
    }

    // MARK: - Private Helpers

    private func runWithAdminPrivileges(shellCommand: String) throws {
        let escaped = escapeForAppleScriptDoubleQuotes(shellCommand)
        let appleScript = "do shell script \"\(escaped)\" with administrator privileges"
        let result = runProcess(executable: osascriptPath, arguments: ["-e", appleScript])

        if result.status == 0 {
            return
        }

        let err = result.stderr.trimmingCharacters(in: .whitespacesAndNewlines)
        if err.contains("-128") || err.localizedCaseInsensitiveContains("User canceled") {
            throw PmsetError.userCancelled
        }
        throw PmsetError.commandFailed(err)
    }

    private func escapeForAppleScriptDoubleQuotes(_ input: String) -> String {
        input
            .replacingOccurrences(of: "\\", with: "\\\\")
            .replacingOccurrences(of: "\"", with: "\\\"")
            .replacingOccurrences(of: "\n", with: "; ")
    }

    private func runProcess(executable: String, arguments: [String]) -> ProcessResult {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: executable)
        process.arguments = arguments

        let stdoutPipe = Pipe()
        let stderrPipe = Pipe()
        process.standardOutput = stdoutPipe
        process.standardError = stderrPipe

        do {
            try process.run()
        } catch {
            return ProcessResult(status: -1, stdout: "", stderr: error.localizedDescription)
        }

        let stdoutData = stdoutPipe.fileHandleForReading.readDataToEndOfFile()
        let stderrData = stderrPipe.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()

        return ProcessResult(
            status: process.terminationStatus,
            stdout: String(data: stdoutData, encoding: .utf8) ?? "",
            stderr: String(data: stderrData, encoding: .utf8) ?? ""
        )
    }
}
