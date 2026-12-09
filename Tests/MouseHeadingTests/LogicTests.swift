import CoreGraphics
import XCTest
@testable import MouseHeading

final class LogicTests: XCTestCase {
    private func screen(_ id: UInt32, _ rect: CGRect, name: String = "") -> LayoutScreen {
        LayoutScreen(id: id, frame: rect, visibleFrame: rect, name: name)
    }

    func testWizardOrderPutsChosenScreenFirstThenLeftToRight() {
        let screens = [
            screen(1, CGRect(x: 0, y: 0, width: 1000, height: 800), name: "主"),
            screen(2, CGRect(x: -1200, y: 0, width: 1200, height: 800), name: "左"),
            screen(3, CGRect(x: 1000, y: 0, width: 800, height: 800), name: "右"),
            screen(4, CGRect(x: 0, y: 800, width: 1000, height: 600), name: "上"),
        ]
        let order = Geometry.wizardOrder(screens: screens, primary: 1).map(\.id)
        XCTAssertEqual(order, [1, 2, 4, 3])
    }

    func testPhrasesFollowTheZeroScreen() {
        let zero = CGRect(x: 0, y: 0, width: 1000, height: 800)
        XCTAssertEqual(Geometry.phrase(screen: zero, zero: zero), "正前方的屏幕")
        XCTAssertEqual(
            Geometry.phrase(screen: CGRect(x: -1200, y: 0, width: 1200, height: 800), zero: zero),
            "左边的屏幕"
        )
        XCTAssertEqual(
            Geometry.phrase(screen: CGRect(x: 1000, y: 0, width: 800, height: 800), zero: zero),
            "右边的屏幕"
        )
        XCTAssertEqual(
            Geometry.phrase(screen: CGRect(x: 0, y: 800, width: 1000, height: 600), zero: zero),
            "上面的屏幕"
        )
    }

    func testDuplicateSideScreensGetDistinctNames() {
        let screens = [
            screen(1, CGRect(x: 0, y: 0, width: 800, height: 600), name: "中间"),
            screen(2, CGRect(x: -1600, y: 0, width: 800, height: 600), name: "远左"),
            screen(3, CGRect(x: -800, y: 0, width: 800, height: 600), name: "近左"),
        ]
        let phrases = Geometry.phrases(screens: screens, zeroID: 1)
        XCTAssertEqual(phrases[1], "正前方的屏幕")
        XCTAssertNotEqual(phrases[2], phrases[3])
        XCTAssertTrue(phrases[2, default: ""].contains("左边"))
        XCTAssertTrue(phrases[3, default: ""].contains("左边"))
    }

    func testDefaultZeroPrefersTheScreenUnderTheCursor() {
        let screens = [
            screen(1, CGRect(x: 0, y: 0, width: 1000, height: 800)),
            screen(2, CGRect(x: 1000, y: 0, width: 1000, height: 800)),
        ]
        XCTAssertEqual(Geometry.defaultZeroID(screens: screens, cursor: CGPoint(x: 1500, y: 400)), 2)
        XCTAssertEqual(Geometry.defaultZeroID(screens: screens, cursor: nil), 1)
    }

    func testQuartzPointFlipsAgainstThePrimaryHeight() {
        let point = Geometry.quartzPoint(appKit: CGPoint(x: 2400, y: 540), primaryHeight: 900)
        XCTAssertEqual(point, CGPoint(x: 2400, y: 360))
    }

    func testDiagramPutsTheUpperScreenVisuallyHigher() {
        let screens = [
            screen(1, CGRect(x: 0, y: 0, width: 100, height: 100)),
            screen(2, CGRect(x: 0, y: 100, width: 100, height: 100)),
        ]
        let rects = Geometry.diagramRects(screens: screens, in: CGSize(width: 200, height: 200))
        let lower = rects.first { $0.id == 1 }!
        let upper = rects.first { $0.id == 2 }!
        XCTAssertLessThan(upper.rect.midY, lower.rect.midY)
    }

    func testMatcherHopsAfterHoldingStillAndIgnoresMotion() {
        var matcher = HopMatcher()
        let poses = [
            ScreenPose(displayID: 1, yaw: 0, pitch: 0),
            ScreenPose(displayID: 2, yaw: 30, pitch: 0),
        ]
        XCTAssertNil(matcher.feed(yaw: 30, pitch: 0, speed: 1.2, time: 0, poses: poses))
        XCTAssertNil(matcher.feed(yaw: 30, pitch: 0, speed: 0, time: 1, poses: poses))
        let hop = matcher.feed(yaw: 30, pitch: 0, speed: 0, time: 1.5, poses: poses)
        XCTAssertEqual(hop, 2)
        XCTAssertEqual(matcher.activeID, 2)
    }

    func testTurningClearsAnUnfinishedDwell() {
        var matcher = HopMatcher()
        let poses = [ScreenPose(displayID: 2, yaw: 30, pitch: 0)]
        XCTAssertNil(matcher.feed(yaw: 30, pitch: 0, speed: 0, time: 0, poses: poses))
        XCTAssertNil(matcher.feed(yaw: 30, pitch: 0, speed: 1, time: 0.25, poses: poses))
        XCTAssertNil(matcher.feed(yaw: 30, pitch: 0, speed: 0, time: 0.5, poses: poses))
        XCTAssertNil(matcher.feed(yaw: 30, pitch: 0, speed: 0, time: 0.75, poses: poses))
        XCTAssertEqual(matcher.feed(yaw: 30, pitch: 0, speed: 0, time: 1, poses: poses), 2)
    }

    func testHysteresisStaysUntilTheOtherScreenIsClearlyCloser() {
        var matcher = HopMatcher()
        let poses = [
            ScreenPose(displayID: 1, yaw: 0, pitch: 0),
            ScreenPose(displayID: 2, yaw: 30, pitch: 0),
        ]
        XCTAssertNil(matcher.feed(yaw: 0, pitch: 0, speed: 0, time: 0, poses: poses))
        XCTAssertEqual(matcher.feed(yaw: 0, pitch: 0, speed: 0, time: 0.4, poses: poses), 1)

        XCTAssertNil(matcher.feed(yaw: 16, pitch: 0, speed: 0, time: 2, poses: poses))
        XCTAssertNil(matcher.feed(yaw: 16, pitch: 0, speed: 0, time: 3, poses: poses))
        XCTAssertEqual(matcher.activeID, 1)

        XCTAssertNil(matcher.feed(yaw: 20, pitch: 0, speed: 0, time: 4, poses: poses))
        XCTAssertEqual(matcher.feed(yaw: 20, pitch: 0, speed: 0, time: 4.4, poses: poses), 2)
    }

    func testHopIntervalBlocksASecondJump() {
        var matcher = HopMatcher()
        let poses = [
            ScreenPose(displayID: 1, yaw: 0, pitch: 0),
            ScreenPose(displayID: 2, yaw: 40, pitch: 0),
        ]
        XCTAssertNil(matcher.feed(yaw: 0, pitch: 0, speed: 0, time: 0, poses: poses))
        XCTAssertEqual(matcher.feed(yaw: 0, pitch: 0, speed: 0, time: 0.4, poses: poses), 1)
        XCTAssertNil(matcher.feed(yaw: 40, pitch: 0, speed: 0, time: 0.5, poses: poses))
        XCTAssertNil(matcher.feed(yaw: 40, pitch: 0, speed: 0, time: 0.9, poses: poses))
        XCTAssertEqual(matcher.feed(yaw: 40, pitch: 0, speed: 0, time: 1.3, poses: poses), 2)
    }

    func testMissingZeroDisplayDropsTheCalibration() {
        let stored = StoredCalibration(
            zeroDisplayID: 1,
            poses: [
                ScreenPose(displayID: 1, yaw: 0, pitch: 0),
                ScreenPose(displayID: 2, yaw: 20, pitch: 0),
            ]
        )
        let withoutZero = [screen(2, CGRect(x: 0, y: 0, width: 100, height: 100))]
        XCTAssertNil(CalibrationHealth.usable(stored, screens: withoutZero))

        let withoutSide = [
            screen(1, CGRect(x: 0, y: 0, width: 100, height: 100)),
            screen(3, CGRect(x: 100, y: 0, width: 100, height: 100)),
        ]
        let usable = CalibrationHealth.usable(stored, screens: withoutSide)
        XCTAssertEqual(usable?.poses.map(\.displayID), [1])
        XCTAssertEqual(CalibrationHealth.uncalibratedIDs(usable, screens: withoutSide), [3])
    }

    func testDirectionAgreesWithTheSideOfTheScreen() {
        let zero = CGRect(x: 0, y: 0, width: 1000, height: 800)
        let left = CGRect(x: -1200, y: 0, width: 1200, height: 800)
        let right = CGRect(x: 1000, y: 0, width: 800, height: 800)
        let above = CGRect(x: 0, y: 800, width: 1000, height: 600)
        let below = CGRect(x: 0, y: -700, width: 1000, height: 600)
        XCTAssertTrue(Geometry.directionAgrees(yaw: -10, pitch: 0, screen: left, zero: zero))
        XCTAssertFalse(Geometry.directionAgrees(yaw: 10, pitch: 0, screen: left, zero: zero))
        XCTAssertFalse(Geometry.directionAgrees(yaw: -1, pitch: 0, screen: left, zero: zero))
        XCTAssertTrue(Geometry.directionAgrees(yaw: 10, pitch: 0, screen: right, zero: zero))
        XCTAssertTrue(Geometry.directionAgrees(yaw: 0, pitch: 10, screen: above, zero: zero))
        XCTAssertFalse(Geometry.directionAgrees(yaw: 0, pitch: -10, screen: above, zero: zero))
        XCTAssertTrue(Geometry.directionAgrees(yaw: 0, pitch: -10, screen: below, zero: zero))
        XCTAssertTrue(Geometry.directionAgrees(yaw: 40, pitch: -20, screen: zero, zero: zero))
        XCTAssertTrue(Geometry.directionAgrees(yaw: -10, pitch: 10, screen: CGRect(x: -1200, y: 800, width: 1000, height: 600), zero: zero))
        XCTAssertFalse(Geometry.directionAgrees(yaw: -10, pitch: -10, screen: CGRect(x: -1200, y: 800, width: 1000, height: 600), zero: zero))
    }

    func testPoseAverageUsesTheMeanAndTheNearestSample() {
        let mean = PoseAverage.mean(yaw: [0, 10, 4], pitch: [0, 0, 2])
        XCTAssertEqual(mean?.yaw ?? -1, 14.0 / 3, accuracy: 0.0001)
        XCTAssertEqual(mean?.pitch ?? -1, 2.0 / 3, accuracy: 0.0001)
        XCTAssertNil(PoseAverage.mean(yaw: [], pitch: []))
        XCTAssertNil(PoseAverage.mean(yaw: [1], pitch: []))
        XCTAssertEqual(PoseAverage.indexClosestToMean(yaw: [0, 10, 4], pitch: [0, 0, 0]), 2)
    }

    func testCaptureGateWaitsForStillnessAndAMatchingDirection() {
        XCTAssertEqual(CaptureGate.progress(held: 0.2, dwell: 0.4), 0.5, accuracy: 0.0001)
        XCTAssertFalse(CaptureGate.zeroReady(still: true, held: 0.2, dwell: 0.4))
        XCTAssertTrue(CaptureGate.zeroReady(still: true, held: 0.4, dwell: 0.4))
        XCTAssertFalse(CaptureGate.zeroReady(still: false, held: 0.4, dwell: 0.4))
        XCTAssertFalse(
            CaptureGate.shouldAutoCapture(
                still: true,
                separation: 12,
                directionOK: false,
                held: 0.4,
                autoSeparation: 5,
                dwell: 0.4
            )
        )
        XCTAssertFalse(
            CaptureGate.shouldAutoCapture(
                still: true,
                separation: 3,
                directionOK: true,
                held: 0.4,
                autoSeparation: 5,
                dwell: 0.4
            )
        )
        XCTAssertTrue(
            CaptureGate.screenReady(still: true, separation: 3, directionOK: true, minimumSeparation: 2)
        )
        XCTAssertTrue(
            CaptureGate.shouldAutoCapture(
                still: true,
                separation: 8,
                directionOK: true,
                held: 0.4,
                autoSeparation: 5,
                dwell: 0.4
            )
        )
    }

    func testAimedIDFollowsTheNearerScreenOnlyWhenStill() {
        let matcher = HopMatcher()
        let poses = [
            ScreenPose(displayID: 1, yaw: 0, pitch: 0),
            ScreenPose(displayID: 2, yaw: 30, pitch: 0),
        ]
        XCTAssertNil(matcher.aimedID(yaw: 30, pitch: 0, speed: 1, poses: poses))
        XCTAssertEqual(matcher.aimedID(yaw: 30, pitch: 0, speed: 0, poses: poses), 2)
        XCTAssertEqual(matcher.aimedID(yaw: 4, pitch: 0, speed: 0, poses: poses), 1)
    }

    func testCalibrationRoundTrip() throws {
        let stored = StoredCalibration(
            zeroDisplayID: 7,
            poses: [
                ScreenPose(displayID: 7, yaw: 0, pitch: 0),
                ScreenPose(displayID: 8, yaw: -18.5, pitch: 4),
            ]
        )
        let data = try JSONEncoder().encode(stored)
        let decoded = try JSONDecoder().decode(StoredCalibration.self, from: data)
        XCTAssertEqual(decoded, stored)
    }
}
