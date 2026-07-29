import XCTest

@testable import MiddleDragCore

final class FusionNavigationRecognizerTests: XCTestCase {
    private var recognizer: FusionNavigationRecognizer!
    private var delegate: RecordingFusionNavigationDelegate!

    override func setUp() {
        super.setUp()
        recognizer = FusionNavigationRecognizer()
        delegate = RecordingFusionNavigationDelegate()
        recognizer.delegate = delegate
    }

    func testTwoFingerTranslationSelectsPanAndProducesUpdates() {
        process([
            makeTouch(id: 1, x: 0.35, y: 0.50),
            makeTouch(id: 2, x: 0.65, y: 0.50),
        ])
        process([
            makeTouch(id: 1, x: 0.356, y: 0.50),
            makeTouch(id: 2, x: 0.656, y: 0.50),
        ])

        XCTAssertEqual(recognizer.mode, .pan)
        XCTAssertEqual(delegate.panBeginCount, 1)
        XCTAssertEqual(delegate.zoomBeginCount, 0)

        process([
            makeTouch(id: 1, x: 0.359, y: 0.502),
            makeTouch(id: 2, x: 0.659, y: 0.502),
        ])

        XCTAssertEqual(delegate.panUpdates.count, 1)
        XCTAssertEqual(delegate.panUpdates[0].x, 0.003, accuracy: 0.0001)
        XCTAssertEqual(delegate.panUpdates[0].y, 0.002, accuracy: 0.0001)
    }

    func testSymmetricFingerSpanChangeSelectsZoomAndProducesUpdates() {
        process([
            makeTouch(id: 1, x: 0.40, y: 0.50),
            makeTouch(id: 2, x: 0.60, y: 0.50),
        ])
        process([
            makeTouch(id: 1, x: 0.395, y: 0.50),
            makeTouch(id: 2, x: 0.605, y: 0.50),
        ])

        XCTAssertEqual(recognizer.mode, .zoom)
        XCTAssertEqual(delegate.zoomBeginCount, 1)
        XCTAssertEqual(delegate.panBeginCount, 0)

        process([
            makeTouch(id: 1, x: 0.39, y: 0.50),
            makeTouch(id: 2, x: 0.61, y: 0.50),
        ])

        XCTAssertEqual(delegate.zoomUpdates.count, 1)
        XCTAssertGreaterThan(delegate.zoomUpdates[0], 0)
    }

    func testUnevenParallelMovementIsPanNotZoom() {
        process([
            makeTouch(id: 1, x: 0.35, y: 0.50),
            makeTouch(id: 2, x: 0.65, y: 0.50),
        ])

        // Both fingers move right, but one initially lags enough to change the
        // span beyond the old zoom threshold.
        process([
            makeTouch(id: 1, x: 0.355, y: 0.50),
            makeTouch(id: 2, x: 0.651, y: 0.50),
        ])
        XCTAssertNil(recognizer.mode)

        process([
            makeTouch(id: 1, x: 0.358, y: 0.50),
            makeTouch(id: 2, x: 0.652, y: 0.50),
        ])

        XCTAssertEqual(recognizer.mode, .pan)
        XCTAssertEqual(delegate.panBeginCount, 1)
        XCTAssertEqual(delegate.zoomBeginCount, 0)
    }

    func testOneFingerLeadingPinchIsZoomNotPan() {
        process([
            makeTouch(id: 1, x: 0.40, y: 0.50),
            makeTouch(id: 2, x: 0.60, y: 0.50),
        ])
        process([
            makeTouch(id: 1, x: 0.394, y: 0.50),
            makeTouch(id: 2, x: 0.60, y: 0.50),
        ])

        XCTAssertEqual(recognizer.mode, .zoom)
        XCTAssertEqual(delegate.zoomBeginCount, 1)
        XCTAssertEqual(delegate.panBeginCount, 0)
    }

    func testTouchArrayReorderingDoesNotChangePanIntoZoom() {
        process([
            makeTouch(id: 1, x: 0.35, y: 0.50),
            makeTouch(id: 2, x: 0.65, y: 0.50),
        ])
        process([
            makeTouch(id: 2, x: 0.656, y: 0.50),
            makeTouch(id: 1, x: 0.356, y: 0.50),
        ])

        XCTAssertEqual(recognizer.mode, .pan)
        XCTAssertEqual(delegate.panBeginCount, 1)
        XCTAssertEqual(delegate.zoomBeginCount, 0)
    }

    func testModifierAndNonFusionFramesDoNotStartNavigation() {
        process(
            [
                makeTouch(id: 1, x: 0.35, y: 0.50),
                makeTouch(id: 2, x: 0.65, y: 0.50),
            ],
            targetWindowIsEligible: false
        )
        XCTAssertFalse(recognizer.isTracking)

        process(
            [
                makeTouch(id: 1, x: 0.35, y: 0.50),
                makeTouch(id: 2, x: 0.65, y: 0.50),
            ],
            blockedModifierIsHeld: true
        )
        XCTAssertFalse(recognizer.isTracking)
        XCTAssertEqual(delegate.trackingStartCount, 0)
    }

    func testThreeFingersFinishActivePan() {
        process([
            makeTouch(id: 1, x: 0.35, y: 0.50),
            makeTouch(id: 2, x: 0.65, y: 0.50),
        ])
        process([
            makeTouch(id: 1, x: 0.356, y: 0.50),
            makeTouch(id: 2, x: 0.656, y: 0.50),
        ])
        XCTAssertEqual(recognizer.mode, .pan)

        process([
            makeTouch(id: 1, x: 0.356, y: 0.50),
            makeTouch(id: 2, x: 0.656, y: 0.50),
            makeTouch(id: 3, x: 0.50, y: 0.70),
        ])

        XCTAssertFalse(recognizer.isTracking)
        XCTAssertEqual(delegate.finishedModes, [.pan])
    }

    func testNativeScrollAndMagnifyAreSuppressedOnlyWhileTracking() {
        let gestureType = CGEventType(
            rawValue: FusionNativeEventFilter.gestureEventTypeRawValue
        )!
        let magnifyType = CGEventType(
            rawValue: FusionNativeEventFilter.magnifyEventTypeRawValue
        )!

        XCTAssertTrue(
            FusionNativeEventFilter.shouldSuppress(
                gestureType,
                whileNavigationTracking: true
            )
        )
        XCTAssertTrue(
            FusionNativeEventFilter.shouldSuppress(
                .scrollWheel,
                whileNavigationTracking: true
            )
        )
        XCTAssertTrue(
            FusionNativeEventFilter.shouldSuppress(
                magnifyType,
                whileNavigationTracking: true
            )
        )
        XCTAssertFalse(
            FusionNativeEventFilter.shouldSuppress(
                gestureType,
                whileNavigationTracking: false
            )
        )
        XCTAssertFalse(
            FusionNativeEventFilter.shouldSuppress(
                magnifyType,
                whileNavigationTracking: false
            )
        )
    }

    private func process(
        _ touches: [MTTouch],
        targetWindowIsEligible: Bool = true,
        blockedModifierIsHeld: Bool = false
    ) {
        let pointer = UnsafeMutablePointer<MTTouch>.allocate(
            capacity: max(touches.count, 1)
        )
        defer { unsafe pointer.deallocate() }

        for (index, touch) in touches.enumerated() {
            unsafe pointer[index] = touch
        }

        unsafe recognizer.processTouches(
            UnsafeMutableRawPointer(pointer),
            count: touches.count,
            targetWindowIsEligible: targetWindowIsEligible,
            blockedModifierIsHeld: blockedModifierIsHeld
        )
    }

    private func makeTouch(id: Int32, x: Float, y: Float) -> MTTouch {
        let position = MTPoint(x: x, y: y)
        let vector = MTVector(
            position: position,
            velocity: MTPoint(x: 0, y: 0)
        )
        return MTTouch(
            frame: 0,
            timestamp: 0,
            pathIndex: id,
            state: TouchState.active.rawValue,
            fingerID: id,
            handID: 0,
            normalizedVector: vector,
            zTotal: 0.5,
            field9: 0,
            angle: 0,
            majorAxis: 0.1,
            minorAxis: 0.1,
            absoluteVector: vector,
            field14: 0,
            field15: 0,
            zDensity: 0
        )
    }
}

private final class RecordingFusionNavigationDelegate:
    FusionNavigationRecognizerDelegate
{
    var trackingStartCount = 0
    var panBeginCount = 0
    var zoomBeginCount = 0
    var panUpdates: [(x: Float, y: Float)] = []
    var zoomUpdates: [Float] = []
    var finishedModes: [FusionNavigationRecognizer.Mode?] = []

    func fusionNavigationRecognizerDidStartTracking(
        _ recognizer: FusionNavigationRecognizer
    ) {
        trackingStartCount += 1
    }

    func fusionNavigationRecognizerDidBeginPanning(
        _ recognizer: FusionNavigationRecognizer
    ) {
        panBeginCount += 1
    }

    func fusionNavigationRecognizer(
        _ recognizer: FusionNavigationRecognizer,
        didUpdatePanByX deltaX: Float,
        y deltaY: Float
    ) {
        panUpdates.append((deltaX, deltaY))
    }

    func fusionNavigationRecognizerDidBeginZooming(
        _ recognizer: FusionNavigationRecognizer
    ) {
        zoomBeginCount += 1
    }

    func fusionNavigationRecognizer(
        _ recognizer: FusionNavigationRecognizer,
        didUpdateZoomBy delta: Float
    ) {
        zoomUpdates.append(delta)
    }

    func fusionNavigationRecognizer(
        _ recognizer: FusionNavigationRecognizer,
        didFinish mode: FusionNavigationRecognizer.Mode?
    ) {
        finishedModes.append(mode)
    }
}
