//
//  MenuBarLayout.swift
//  Rooibos
//
//  Where the black bar is drawn as it slides. Started from Thaw's MenuBarShapePathBuilder
//  (https://github.com/thaw-app/Thaw, Thaw 3), Copyright (c) 2026 Toni Förster, GPL-3.0. See THIRD_PARTY.md.
//
//  Kept free of AppKit screens so it can be tested: the caller passes the bar's rect in the panel's own
//  coordinates.
//

import CoreGraphics

enum MenuBarLayout {
    struct Segment: Equatable {
        var rect: CGRect
        var cornerRadius: CGFloat
    }

    /// The whole bar sliding up into the screen's top edge as one piece: its bottom edge rises while its top
    /// stays at the screen's edge. At `progress` 0 that's the whole bar; at 1 (or under half a point), nothing.
    static func sliding(_ bar: CGRect, progress: CGFloat) -> [Segment] {
        let height = depth(of: bar.height, progress: progress)
        guard height >= 0.5, bar.width > 0 else { return [] }
        return [Segment(rect: CGRect(x: bar.minX, y: bar.maxY - height, width: bar.width, height: height), cornerRadius: 0)]
    }

    /// How far below the screen's top edge a sliding bar's bottom edge is: where the top corners hang from.
    static func depth(of barHeight: CGFloat, progress: CGFloat) -> CGFloat {
        max(0, barHeight) * (1 - min(max(progress, 0), 1))
    }

    /// One path holding every segment.
    static func path(for segments: [Segment]) -> CGPath {
        let path = CGMutablePath()
        for segment in segments {
            path.addRoundedRect(in: segment.rect, cornerWidth: segment.cornerRadius, cornerHeight: segment.cornerRadius)
        }
        return path
    }
}
