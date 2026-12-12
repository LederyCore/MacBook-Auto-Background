import XCTest
@testable import LidAwakeCore

final class LidAwakeCoreTests: XCTestCase {
    func testPmsetParserReadsEnabledAndDisabled() {
        let enabledOutput = """
        System-wide power settings:
        Currently in use:
         standby              1
         SleepDisabled        1
         displaysleep         10
        """
        XCTAssertEqual(PmsetParser.parseSleepDisabled(from: enabledOutput), true)

        let disabledOutput = """
        System-wide power settings:
        Currently in use:
         SleepDisabled\t0
         sleep                1
        """
        XCTAssertEqual(PmsetParser.parseSleepDisabled(from: disabledOutput), false)

        let missingOutput = """
        System-wide power settings:
         displaysleep         10
        """
        XCTAssertNil(PmsetParser.parseSleepDisabled(from: missingOutput))
    }

    func testLanguageResolutionAndLocalization() {
        XCTAssertEqual(AppLanguage.resolve(preferredLanguages: ["ko-KR", "en-US"]), .korean)
        XCTAssertEqual(AppLanguage.resolve(preferredLanguages: ["ko"]), .korean)
        XCTAssertEqual(AppLanguage.resolve(preferredLanguages: ["en-US", "ko-KR"]), .english)
        XCTAssertEqual(AppLanguage.resolve(preferredLanguages: ["ja-JP", "fr-FR"]), .english)
        XCTAssertEqual(AppLanguage.resolve(preferredLanguages: ["ja-JP", "ko-KR"]), .korean)

        XCTAssertEqual(L10n.tr(en: "Hello", ko: "안녕", language: .english), "Hello")
        XCTAssertEqual(L10n.tr(en: "Hello", ko: "안녕", language: .korean), "안녕")
    }

    func testTimeFormatting() {
        XCTAssertEqual(TimeFormatting.formatMenuBarCountdown(seconds: 5340), "1:29")
        XCTAssertEqual(TimeFormatting.formatMenuBarCountdown(seconds: 5341), "1:30")
        XCTAssertEqual(TimeFormatting.formatMenuBarCountdown(seconds: 1800), "0:30")
        XCTAssertEqual(TimeFormatting.formatMenuBarCountdown(seconds: 45), "45s")
        XCTAssertEqual(TimeFormatting.formatDetailedCountdown(seconds: 5345), "01:29:05")

        XCTAssertEqual(TimeFormatting.formatDurationMinutes(30, language: .korean), "30분")
        XCTAssertEqual(TimeFormatting.formatDurationMinutes(60, language: .korean), "1시간")
        XCTAssertEqual(TimeFormatting.formatDurationMinutes(90, language: .korean), "1시간 30분")

        XCTAssertEqual(TimeFormatting.formatDurationMinutes(30, language: .english), "30m")
        XCTAssertEqual(TimeFormatting.formatDurationMinutes(60, language: .english), "1h")
        XCTAssertEqual(TimeFormatting.formatDurationMinutes(90, language: .english), "1h 30m")
    }

    func testBatterySafetyEvaluatorPreWarningCutoffAndDeduplication() {
        var evaluator = BatterySafetyEvaluator()
        let config = BatteryPolicyConfig(
            cutoffEnabled: true,
            cutoffPercent: 20,
            preWarningEnabled: true,
            preWarningOffset: 10
        )

        // Above pre-warning threshold -> none
        XCTAssertEqual(
            evaluator.evaluate(
                reading: BatteryReading(hasBattery: true, percentage: 35, isOnBatteryPower: true),
                isAwakeActive: true,
                config: config
            ),
            .none
        )

        // Hits 30% -> pre-warning fires once
        XCTAssertEqual(
            evaluator.evaluate(
                reading: BatteryReading(hasBattery: true, percentage: 30, isOnBatteryPower: true),
                isAwakeActive: true,
                config: config
            ),
            .sendPreWarning(warningThreshold: 30, cutoffThreshold: 20)
        )

        // Stays at 28% -> deduplicated
        XCTAssertEqual(
            evaluator.evaluate(
                reading: BatteryReading(hasBattery: true, percentage: 28, isOnBatteryPower: true),
                isAwakeActive: true,
                config: config
            ),
            .none
        )

        // Drops to 20% -> cutoff triggers with notification
        XCTAssertEqual(
            evaluator.evaluate(
                reading: BatteryReading(hasBattery: true, percentage: 20, isOnBatteryPower: true),
                isAwakeActive: true,
                config: config
            ),
            .triggerCutoff(threshold: 20, shouldNotify: true)
        )

        // Plugging AC resets latches
        XCTAssertEqual(
            evaluator.evaluate(
                reading: BatteryReading(hasBattery: true, percentage: 20, isOnBatteryPower: false),
                isAwakeActive: true,
                config: config
            ),
            .none
        )

        // Unplugging at 29% fires pre-warning again after AC reset
        XCTAssertEqual(
            evaluator.evaluate(
                reading: BatteryReading(hasBattery: true, percentage: 29, isOnBatteryPower: true),
                isAwakeActive: true,
                config: config
            ),
            .sendPreWarning(warningThreshold: 30, cutoffThreshold: 20)
        )
    }

    func testNtfyHeaderEncoder() {
        XCTAssertEqual(NtfyHeaderEncoder.encodeHeaderValue("LidAwake Alert"), "LidAwake Alert")
        let encoded = NtfyHeaderEncoder.encodeHeaderValue("배터리 부족 경고")
        XCTAssertTrue(encoded.hasPrefix("=?UTF-8?B?"))
        XCTAssertTrue(encoded.hasSuffix("?="))
    }

    func testSudoersConfigValidation() {
        XCTAssertTrue(SudoersConfig.isValidUsername("alice.dev_1-mac"))
        XCTAssertFalse(SudoersConfig.isValidUsername("alice; rm -rf /"))
        XCTAssertFalse(SudoersConfig.isValidUsername(""))

        let rule = SudoersConfig.ruleContent(forUsername: "alice")
        XCTAssertNotNil(rule)
        XCTAssertTrue(rule?.contains("alice ALL=(root) NOPASSWD: /usr/bin/pmset -a disablesleep 0, /usr/bin/pmset -a disablesleep 1") == true)
    }
}
