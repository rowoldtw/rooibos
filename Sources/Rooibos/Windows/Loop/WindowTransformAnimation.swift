//
//  WindowTransformAnimation.swift
//  Rooibos
//
//  From Loop (https://github.com/MrKai77/Loop), Copyright (c) Kai Azim and contributors, GPL-3.0.
//  See THIRD_PARTY.md.
//

import Defaults
import SwiftUI

private let log = LoopLog("WindowTransformAnimation")

private enum ResizeAnimationConstraint {
    case none
    case fixedAxes(width: Bool, height: Bool)
    case fixedAspectRatio(CGFloat)

    var hasFixedAxes: Bool {
        if case .fixedAxes = self {
            return true
        }

        return false
    }
}

/// Animate a window's resize!
///
/// Rooibos: on its own thread rather than as an NSAnimation on the main one. Each frame waits on the app (its
/// Accessibility calls are synchronous, and a setSize waits for the app to lay itself out), and some apps
/// take far longer than a frame to answer; on the main thread that held up the glide and everything else
/// Rooibos draws with it (the bar, the corners). Progress follows the clock, so a slow app gets fewer
/// frames but lands on time.
final class WindowTransformAnimation: @unchecked Sendable {
    private let targetFrame: CGRect
    private let window: Window
    private let writer: FrameWriter
    private let bounds: CGRect
    private let shouldSetSize: Bool
    private let duration: Double
    private let frameInterval: Double
    private let completionHandler: @MainActor (Error?) -> ()
    /// Main thread only.
    private var didCallCompletionHandler: Bool = false

    // Read and written only on `queue`, once the glide starts there.
    private var originalFrame: CGRect = .zero
    private var targetEdges: Edge.Set = []
    private var stationaryAxes: (x: Bool, y: Bool) = (false, false)
    private var lastWindowFrame: CGRect = .zero
    private var constraint: ResizeAnimationConstraint = .none

    private let cancelled = NSLock()
    private var isCancelled = false

    // Using ids for each ongoing animation, we can cancel as a new window animation is started for that specific window
    @MainActor static var activeAnimationByWindow: [CGWindowID: WindowTransformAnimation] = [:]
    /// One queue per window, so a glide cut short has stopped writing before the next one starts.
    @MainActor private static var queues: [CGWindowID: DispatchQueue] = [:]
    private let queue: DispatchQueue

    @MainActor
    init(
        _ newRect: CGRect,
        window: Window,
        writer: FrameWriter,
        bounds: CGRect,
        shouldSetSize: Bool,
        completionHandler: @escaping @MainActor (Error?) -> ()
    ) {
        self.targetFrame = newRect
        self.window = window
        self.writer = writer
        self.bounds = bounds
        self.shouldSetSize = shouldSetSize
        self.completionHandler = completionHandler
        // Rooibos: the glide's length is a setting (Loop's is 0.3 s).
        self.duration = Defaults[.windowGlideSpeed].duration
        self.frameInterval = 1 / Double(max(NSScreen.main?.maximumFramesPerSecond ?? 60, 30))
        let id = window.cgWindowID
        if let queue = Self.queues[id] {
            self.queue = queue
        } else {
            self.queue = DispatchQueue(label: "com.rowoldtw.rooibos.glide.\(id)", qos: .userInteractive)
            Self.queues[id] = self.queue
        }

        if let existing = Self.activeAnimationByWindow[id] {
            existing.cancel()
        }

        Self.activeAnimationByWindow[id] = self
    }

    @MainActor
    func start() {
        WindowGlide.observer?.glideBegan(window: window.cgWindowID, target: targetFrame)   // Rooibos
        queue.async { self.run() }
    }

    /// Cut short by another glide of the same window.
    @MainActor
    func cancel() {
        cancelled.withLock { isCancelled = true }
        finish(CancellationError())
    }

    @MainActor
    private func finish(_ error: Error?) {
        guard !didCallCompletionHandler else { return }
        didCallCompletionHandler = true
        if Self.activeAnimationByWindow[window.cgWindowID] === self {
            Self.activeAnimationByWindow[window.cgWindowID] = nil
        }
        WindowGlide.observer?.glideEnded(window: window.cgWindowID)   // Rooibos
        completionHandler(error)
    }

    private var stillGoing: Bool { cancelled.withLock { !isCancelled } }

    /// The glide, on `queue`.
    private func run() {
        guard stillGoing else { return }
        originalFrame = window.frame
        lastWindowFrame = originalFrame
        targetEdges = targetFrame.getEdgesTouchingBounds(bounds)
        stationaryAxes = (
            x: targetFrame.origin.x.approximatelyEquals(to: originalFrame.origin.x, tolerance: 2) &&
                targetFrame.width.approximatelyEquals(to: originalFrame.width, tolerance: 2),
            y: targetFrame.origin.y.approximatelyEquals(to: originalFrame.origin.y, tolerance: 2) &&
                targetFrame.height.approximatelyEquals(to: originalFrame.height, tolerance: 2)
        )

        let began = CACurrentMediaTime()
        var frames = 0
        var slowest = 0.0
        while stillGoing {
            let frameStart = CACurrentMediaTime()
            let time = min(max((frameStart - began) / duration, 0), 1)
            // NSAnimation's ease-out, which Loop's glide went through first.
            let eased = 1 - (1 - time) * (1 - time)
            let value = apply(progress: Float(eased))
            frames += 1
            slowest = max(slowest, CACurrentMediaTime() - frameStart)
            DispatchQueue.main.async {
                guard Self.activeAnimationByWindow[self.window.cgWindowID] === self else { return }
                WindowGlide.observer?.glideProgressed(window: self.window.cgWindowID, progress: value)   // Rooibos
            }
            if time >= 1 { break }
            let wait = frameStart + frameInterval - CACurrentMediaTime()
            if wait > 0 { Thread.sleep(forTimeInterval: wait) }
        }
        // How each app keeps up: a frame slower than the display's is one the app made the glide wait for.
        log.notice(String(format: "Glided %@ in %d frames over %.0f ms, slowest %.1f ms",
                        window.nsRunningApplication?.localizedName ?? "a window", frames,
                        (CACurrentMediaTime() - began) * 1000, slowest * 1000))
        guard stillGoing else { return }
        DispatchQueue.main.async { self.finish(nil) }
    }

    /// Writes one frame of the glide, returning how far along it is.
    private func apply(progress: Float) -> CGFloat {
        let value = CGFloat(1.0 - pow(1.0 - progress, 3))

        let requestedFrame = CGRect(
            x: round(originalFrame.origin.x + value * (targetFrame.origin.x - originalFrame.origin.x)),
            y: round(originalFrame.origin.y + value * (targetFrame.origin.y - originalFrame.origin.y)),
            width: round(originalFrame.size.width + value * (targetFrame.size.width - originalFrame.size.width)),
            height: round(originalFrame.size.height + value * (targetFrame.size.height - originalFrame.size.height))
        )

        var newFrame = requestedFrame
        var currentOrigin = lastWindowFrame.origin
        let resizeTolerance: CGFloat = 2

        let sizeToSet = sizeToSet(for: requestedFrame)

        if shouldSetSize, !lastWindowFrame.size.approximatelyEqual(to: sizeToSet, tolerance: resizeTolerance) {
            let growsHorizontally = sizeToSet.width > lastWindowFrame.width + resizeTolerance
            let growsVertically = sizeToSet.height > lastWindowFrame.height + resizeTolerance

            if let preResizeOrigin = predictedPreResizeOrigin(
                requestedFrame: requestedFrame,
                sizeToSet: sizeToSet
            ) {
                if !lastWindowFrame.origin.approximatelyEqual(to: preResizeOrigin, tolerance: 1) {
                    writer.setPosition(preResizeOrigin)
                    currentOrigin = preResizeOrigin
                }
            } else if growsHorizontally || growsVertically {
                var preResizeOrigin = lastWindowFrame.origin
                if growsHorizontally {
                    preResizeOrigin.x = requestedFrame.origin.x
                }
                if growsVertically {
                    preResizeOrigin.y = requestedFrame.origin.y
                }
                if !lastWindowFrame.origin.approximatelyEqual(to: preResizeOrigin, tolerance: 1) {
                    writer.setPosition(preResizeOrigin)
                    currentOrigin = preResizeOrigin
                }
            }

            writer.setSize(sizeToSet)
            if bounds != .zero {
                let actualFrame = window.frame
                updateConstraint(actualFrame: actualFrame, requestedFrame: requestedFrame, tolerance: resizeTolerance)

                if WindowEngine.shouldAnchorDuringAnimation(
                    actualSize: actualFrame.size,
                    requestedSize: requestedFrame.size
                ) {
                    newFrame = animationAnchoredFrame(
                        for: actualFrame.size,
                        within: requestedFrame,
                        currentOrigin: currentOrigin
                    )
                } else {
                    newFrame = CGRect(
                        origin: requestedFrame.origin,
                        size: actualFrame.size
                    )
                    .pushInside(bounds)
                }
            }
        } else if bounds != .zero, constraint.hasFixedAxes {
            newFrame = animationAnchoredFrame(
                for: lastWindowFrame.size,
                within: requestedFrame,
                currentOrigin: lastWindowFrame.origin
            )
        } else if bounds != .zero {
            newFrame = newFrame.pushInside(bounds)
        }

        if !currentOrigin.approximatelyEqual(to: newFrame.origin, tolerance: 1) {
            writer.setPosition(newFrame.origin)
        }

        lastWindowFrame = window.frame
        return value
    }

    private func animationAnchoredFrame(
        for actualSize: CGSize,
        within requestedFrame: CGRect,
        currentOrigin: CGPoint
    ) -> CGRect {
        var frame = WindowEngine.anchoredFrame(
            for: actualSize,
            within: requestedFrame,
            targetEdges: targetEdges,
            bounds: bounds
        )

        if stationaryAxes.x, actualSize.width.approximatelyEquals(to: requestedFrame.width, tolerance: 2) {
            frame.origin.x = currentOrigin.x
        }
        if stationaryAxes.y, actualSize.height.approximatelyEquals(to: requestedFrame.height, tolerance: 2) {
            frame.origin.y = currentOrigin.y
        }

        return frame.pushInside(bounds)
    }

    private func sizeToSet(for requestedFrame: CGRect) -> CGSize {
        switch constraint {
        case .none, .fixedAspectRatio:
            requestedFrame.size
        case let .fixedAxes(width, height):
            CGSize(
                width: width ? lastWindowFrame.width : requestedFrame.width,
                height: height ? lastWindowFrame.height : requestedFrame.height
            )
        }
    }

    private func predictedPreResizeOrigin(requestedFrame: CGRect, sizeToSet: CGSize) -> CGPoint? {
        guard case let .fixedAspectRatio(aspectRatio) = constraint,
              bounds != .zero else {
            return nil
        }

        let predictedSize = sizeToSet.fitting(aspectRatio: aspectRatio)
        return animationAnchoredFrame(
            for: predictedSize,
            within: requestedFrame,
            currentOrigin: lastWindowFrame.origin
        )
        .origin
    }

    private func updateConstraint(actualFrame: CGRect, requestedFrame: CGRect, tolerance: CGFloat) {
        let acceptedSize = actualFrame.size
        guard acceptedSize.width <= requestedFrame.width + tolerance,
              acceptedSize.height <= requestedFrame.height + tolerance else {
            constraint = .none
            return
        }

        let requestedWidthChanged = !requestedFrame.width.approximatelyEquals(
            to: lastWindowFrame.width,
            tolerance: tolerance
        )
        let requestedHeightChanged = !requestedFrame.height.approximatelyEquals(
            to: lastWindowFrame.height,
            tolerance: tolerance
        )

        if requestedWidthChanged, requestedHeightChanged,
           hasStableAspectRatio(acceptedSize, comparedTo: lastWindowFrame.size),
           WindowEngine.shouldAnchorDuringAnimation(
               actualSize: acceptedSize,
               requestedSize: requestedFrame.size,
               tolerance: tolerance
           ), acceptedSize.width > 0, acceptedSize.height > 0 {
            constraint = .fixedAspectRatio(acceptedSize.width / acceptedSize.height)
            return
        }

        if case .fixedAxes = constraint {
            return
        }

        let shouldLockWidth = shouldLockSizeAxis(
            actual: actualFrame.width,
            previous: lastWindowFrame.width,
            requested: requestedFrame.width,
            tolerance: tolerance
        )

        let shouldLockHeight = shouldLockSizeAxis(
            actual: actualFrame.height,
            previous: lastWindowFrame.height,
            requested: requestedFrame.height,
            tolerance: tolerance
        )

        if didSizeChange(acceptedSize, comparedTo: lastWindowFrame.size, tolerance: tolerance),
           hasStableAspectRatio(acceptedSize, comparedTo: lastWindowFrame.size),
           WindowEngine.shouldAnchorDuringAnimation(
               actualSize: acceptedSize,
               requestedSize: requestedFrame.size,
               tolerance: tolerance
           ), acceptedSize.width > 0, acceptedSize.height > 0 {
            constraint = .fixedAspectRatio(acceptedSize.width / acceptedSize.height)
            return
        }

        if shouldLockWidth || shouldLockHeight {
            constraint = .fixedAxes(width: shouldLockWidth, height: shouldLockHeight)
        }
    }

    private func didSizeChange(_ size: CGSize, comparedTo previousSize: CGSize, tolerance: CGFloat) -> Bool {
        !size.approximatelyEqual(to: previousSize, tolerance: tolerance)
    }

    private func hasStableAspectRatio(_ size: CGSize, comparedTo previousSize: CGSize) -> Bool {
        guard size.width > 0, size.height > 0,
              previousSize.width > 0, previousSize.height > 0 else {
            return false
        }

        return (size.width / size.height).approximatelyEquals(
            to: previousSize.width / previousSize.height,
            tolerance: 0.01
        )
    }

    private func shouldLockSizeAxis(
        actual: CGFloat,
        previous: CGFloat,
        requested: CGFloat,
        tolerance: CGFloat
    ) -> Bool {
        let requestedChanged = !requested.approximatelyEquals(to: previous, tolerance: tolerance)
        let actualDidNotChange = actual.approximatelyEquals(to: previous, tolerance: tolerance)
        let constrainedBelowRequest = actual <= requested + tolerance

        return requestedChanged && actualDidNotChange && constrainedBelowRequest
    }
}
