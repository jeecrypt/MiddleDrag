import CoreGraphics
import Foundation

/// Recognizes unmodified two-finger Fusion navigation directly from the
/// MultitouchSupport frame stream.
///
/// A gesture is classified once, after a small dead zone:
/// - centroid translation becomes a pan;
/// - finger-span change becomes a zoom.
///
/// Keeping the classification for the lifetime of the gesture prevents small
/// differences in finger speed from repeatedly switching between pan and zoom.
final class FusionNavigationRecognizer {

    enum Mode: Equatable {
        case pan
        case zoom
    }

    weak var delegate: FusionNavigationRecognizerDelegate?

    /// Normalized trackpad translation required before a pan is selected.
    var panActivationThreshold: Float = 0.004

    /// Relative finger-span change required before a zoom is selected.
    /// This is measured in logarithmic units, so it behaves consistently for
    /// narrow and wide starting finger positions.
    var zoomActivationThreshold: Float = 0.010

    /// Reject discontinuities caused by a finger being replaced.
    var maximumFrameTranslation: Float = 0.15
    var maximumFrameZoomDelta: Float = 0.20

    private(set) var mode: Mode?
    private(set) var isTracking = false

    private var initialFingerPositions: [MTPoint] = []
    private var initialCentroid: MTPoint?
    private var initialSpan: Float?
    private var lastCentroid: MTPoint?
    private var lastSpan: Float?
    private var smoothedZoomDelta: Float = 0

    /// Process one copied MultitouchSupport frame.
    ///
    /// - Parameters:
    ///   - targetWindowIsEligible: True when the gesture began over a Fusion window.
    ///   - blockedModifierIsHeld: True while the modifier reserved for orbit is held.
    func processTouches(
        _ touches: UnsafeMutableRawPointer,
        count: Int,
        targetWindowIsEligible: Bool,
        blockedModifierIsHeld: Bool
    ) {
        guard targetWindowIsEligible, !blockedModifierIsHeld else {
            finishGesture()
            return
        }

        let touchArray = unsafe touches.bindMemory(to: MTTouch.self, capacity: count)
        var fingers: [MTPoint] = []
        fingers.reserveCapacity(2)

        for index in 0..<count {
            let touch = unsafe touchArray[index]
            if touch.state == TouchState.touching.rawValue
                || touch.state == TouchState.active.rawValue
            {
                fingers.append(touch.normalizedVector.position)
            }
        }

        guard fingers.count == 2 else {
            finishGesture()
            return
        }

        // MultitouchSupport does not promise a stable array order. Match the
        // current contacts to their starting positions before comparing their
        // individual motion, so an order swap cannot turn a pan into a pinch.
        let alignedFingers = alignToInitialFingerOrder(fingers)
        let centroid = alignedFingers[0].midpoint(with: alignedFingers[1])
        let span = alignedFingers[0].distance(to: alignedFingers[1])
        guard span > 0.001 else {
            finishGesture()
            return
        }

        guard let startCentroid = initialCentroid, let startSpan = initialSpan,
            let previousCentroid = lastCentroid, let previousSpan = lastSpan
        else {
            isTracking = true
            initialFingerPositions = alignedFingers
            initialCentroid = centroid
            initialSpan = span
            lastCentroid = centroid
            lastSpan = span
            delegate?.fusionNavigationRecognizerDidStartTracking(self)
            return
        }

        if mode == nil {
            let firstStart = initialFingerPositions[0]
            let secondStart = initialFingerPositions[1]
            let firstDelta = MTPoint(
                x: alignedFingers[0].x - firstStart.x,
                y: alignedFingers[0].y - firstStart.y
            )
            let secondDelta = MTPoint(
                x: alignedFingers[1].x - secondStart.x,
                y: alignedFingers[1].y - secondStart.y
            )

            // A two-finger pan moves both contacts in the same direction. A
            // pinch moves them oppositely (or keeps one nearly stationary)
            // along their separation axis. Looking at both contacts avoids
            // treating harmless span noise during a pan as zoom.
            let panDistance = startCentroid.distance(to: centroid)
            let panScore =
                panDistance / max(panActivationThreshold, Float.ulpOfOne)
            let zoomDistance = abs(log(span / startSpan))
            let zoomScore =
                zoomDistance
                / max(zoomActivationThreshold, Float.ulpOfOne)

            let firstMagnitude = magnitude(of: firstDelta)
            let secondMagnitude = magnitude(of: secondDelta)
            let directionAgreement: Float
            if firstMagnitude > 0.000_5, secondMagnitude > 0.000_5 {
                directionAgreement =
                    dot(firstDelta, secondDelta)
                    / (firstMagnitude * secondMagnitude)
            } else {
                directionAgreement = 0
            }

            let initialAxis = MTPoint(
                x: (secondStart.x - firstStart.x) / startSpan,
                y: (secondStart.y - firstStart.y) / startSpan
            )
            let relativeMovement = MTPoint(
                x: secondDelta.x - firstDelta.x,
                y: secondDelta.y - firstDelta.y
            )
            let radialMovement = abs(dot(relativeMovement, initialAxis))

            let fingersMoveTogether = directionAgreement >= 0.30
            let fingersMoveOppositely = directionAgreement <= -0.15
            let pinchDominatesTranslation =
                radialMovement >= max(0.001, panDistance * 1.25)

            let confidentZoom =
                zoomScore >= 1
                && !fingersMoveTogether
                && (fingersMoveOppositely || pinchDominatesTranslation)
            let confidentPan =
                panScore >= 1
                && (fingersMoveTogether
                    || zoomScore < 1
                    || radialMovement <= panDistance * 0.90)

            guard confidentZoom || confidentPan || panScore >= 2 || zoomScore >= 2
            else {
                lastCentroid = centroid
                lastSpan = span
                return
            }

            if confidentZoom
                || (!confidentPan
                    && !fingersMoveTogether
                    && (fingersMoveOppositely
                        || radialMovement >= max(0.001, panDistance * 1.10)))
            {
                mode = .zoom
                delegate?.fusionNavigationRecognizerDidBeginZooming(self)
            } else {
                mode = .pan
                delegate?.fusionNavigationRecognizerDidBeginPanning(self)
            }

            // Do not emit the activation dead-zone as one large first update.
            lastCentroid = centroid
            lastSpan = span
            return
        }

        switch mode {
        case .pan:
            let deltaX = centroid.x - previousCentroid.x
            let deltaY = centroid.y - previousCentroid.y

            if abs(deltaX) < maximumFrameTranslation
                && abs(deltaY) < maximumFrameTranslation
                && (abs(deltaX) > 0.000_01 || abs(deltaY) > 0.000_01)
            {
                delegate?.fusionNavigationRecognizer(
                    self,
                    didUpdatePanByX: deltaX,
                    y: deltaY
                )
            }

        case .zoom:
            let rawDelta = log(span / previousSpan)
            if abs(rawDelta) < maximumFrameZoomDelta {
                // A light EMA removes contact-shape noise without adding the
                // latency that made Fusion's native gesture path feel choppy.
                smoothedZoomDelta = smoothedZoomDelta * 0.25 + rawDelta * 0.75
                if abs(smoothedZoomDelta) > 0.000_01 {
                    delegate?.fusionNavigationRecognizer(
                        self,
                        didUpdateZoomBy: smoothedZoomDelta
                    )
                }
            }

        case nil:
            break
        }

        lastCentroid = centroid
        lastSpan = span
    }

    func cancel() {
        finishGesture()
    }

    private func alignToInitialFingerOrder(_ fingers: [MTPoint]) -> [MTPoint] {
        guard initialFingerPositions.count == 2 else { return fingers }

        let directCost =
            initialFingerPositions[0].distance(to: fingers[0])
            + initialFingerPositions[1].distance(to: fingers[1])
        let swappedCost =
            initialFingerPositions[0].distance(to: fingers[1])
            + initialFingerPositions[1].distance(to: fingers[0])

        return directCost <= swappedCost
            ? fingers
            : [fingers[1], fingers[0]]
    }

    private func magnitude(of vector: MTPoint) -> Float {
        sqrt(vector.x * vector.x + vector.y * vector.y)
    }

    private func dot(_ first: MTPoint, _ second: MTPoint) -> Float {
        first.x * second.x + first.y * second.y
    }

    private func finishGesture() {
        guard isTracking else {
            resetState()
            return
        }

        let finishedMode = mode
        resetState()
        delegate?.fusionNavigationRecognizer(
            self,
            didFinish: finishedMode
        )
    }

    private func resetState() {
        mode = nil
        isTracking = false
        initialFingerPositions = []
        initialCentroid = nil
        initialSpan = nil
        lastCentroid = nil
        lastSpan = nil
        smoothedZoomDelta = 0
    }
}

protocol FusionNavigationRecognizerDelegate: AnyObject {
    func fusionNavigationRecognizerDidStartTracking(
        _ recognizer: FusionNavigationRecognizer
    )

    func fusionNavigationRecognizerDidBeginPanning(
        _ recognizer: FusionNavigationRecognizer
    )

    func fusionNavigationRecognizer(
        _ recognizer: FusionNavigationRecognizer,
        didUpdatePanByX deltaX: Float,
        y deltaY: Float
    )

    func fusionNavigationRecognizerDidBeginZooming(
        _ recognizer: FusionNavigationRecognizer
    )

    func fusionNavigationRecognizer(
        _ recognizer: FusionNavigationRecognizer,
        didUpdateZoomBy delta: Float
    )

    func fusionNavigationRecognizer(
        _ recognizer: FusionNavigationRecognizer,
        didFinish mode: FusionNavigationRecognizer.Mode?
    )
}

/// Filters the two native macOS event streams that duplicate navigation while
/// the high-rate MultitouchSupport recognizer owns a Fusion gesture.
///
/// At the Quartz event-tap layer, trackpad gestures arrive in the generic
/// NX_GESTURE envelope (raw type 29). AppKit later exposes a pinch to the
/// focused application as NSEventTypeMagnify (raw type 30), so keep both bits
/// for compatibility across macOS event paths.
enum FusionNativeEventFilter {
    static let gestureEventTypeRawValue: UInt32 = 29
    static let magnifyEventTypeRawValue: UInt32 = 30

    static func shouldSuppress(
        _ type: CGEventType,
        whileNavigationTracking isTracking: Bool
    ) -> Bool {
        guard isTracking else { return false }
        return type == .scrollWheel
            || type.rawValue == gestureEventTypeRawValue
            || type.rawValue == magnifyEventTypeRawValue
    }
}
