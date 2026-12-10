// SPDX-FileCopyrightText: 2026 Alexandru Ciobanu
// SPDX-License-Identifier: MIT

import Foundation
import ZenTouchCore

private func finger(_ id: Int, _ x: Double, _ y: Double) -> Touch { Touch(id: id, x: x, y: y) }
private func finger(_ x: Double, _ y: Double) -> Touch { finger(1, x, y) }

func tapDoesNotPressUntilLift() throws {
    var engine = GestureEngine(width: 1000, height: 1000)
    try expect(engine.process([finger(0.5, 0.5)], time: 0) == [.move(Point(x: 500, y: 500))])
    try expect(engine.process([], time: 0.1) == [.click(Point(x: 500, y: 500), right: false)])
}

func cancelledDragAlwaysReleasesButton() throws {
    var engine = GestureEngine(width: 1000, height: 1000)
    _ = engine.process([finger(0.5, 0.5)], time: 0)
    try expect(
        engine.process([finger(0.52, 0.5)], time: 0.1) == [.down(Point(x: 500, y: 500)), .drag(Point(x: 520, y: 500))])
    try expect(engine.cancel() == [.up(Point(x: 520, y: 500))])
    try expect(engine.process([], time: 0.2).isEmpty)
}

func twoFingerScrollHasPhasesAndNoAccidentalClick() throws {
    var engine = GestureEngine(width: 1000, height: 1000)
    _ = engine.process([finger(1, 0.4, 0.5), finger(2, 0.6, 0.5)], time: 0)
    let actions = engine.process([finger(1, 0.4, 0.52), finger(2, 0.6, 0.52)], time: 0.1)
    try expect(actions.count == 2)
    try expect(actions[0] == .scroll(Point(x: 500, y: 500), dx: 0, dy: 0, phase: .began))
    _ = engine.process([finger(1, 0.4, 0.52)], time: 0.2)
    try expect(engine.process([], time: 0.3).isEmpty)
}

func sequentialTwoFingerLiftRightClicksOnce() throws {
    var engine = GestureEngine(width: 1000, height: 1000)
    _ = engine.process([finger(1, 0.4, 0.5), finger(2, 0.6, 0.5)], time: 0)
    try expect(engine.process([finger(1, 0.4, 0.5)], time: 0.1) == [.click(Point(x: 500, y: 500), right: true)])
    try expect(engine.process([], time: 0.2).isEmpty)
}

func pinchIsOptInAndLatchesUntilLift() throws {
    var engine = GestureEngine(width: 1000, height: 1000, pinchEnabled: true)
    _ = engine.process([finger(1, 0.4, 0.5), finger(2, 0.6, 0.5)], time: 0)
    let actions = engine.process([finger(1, 0.38, 0.5), finger(2, 0.62, 0.5)], time: 0.1)
    try expect(actions.count == 2)
    try expect(actions.first == .magnify(Point(x: 500, y: 500), delta: 0, phase: .began))
    try expect(engine.process([], time: 0.2) == [.magnify(Point(x: 500, y: 500), delta: 0, phase: .ended)])
}

func disabledPinchCannotBecomeRightClick() throws {
    var engine = GestureEngine(width: 1000, height: 1000)
    _ = engine.process([finger(1, 0.4, 0.5), finger(2, 0.6, 0.5)], time: 0)
    _ = engine.process([finger(1, 0.38, 0.5), finger(2, 0.62, 0.5)], time: 0.1)
    try expect(engine.process([], time: 0.2).isEmpty)
}

func addedThirdFingerCancelsDragWithoutClick() throws {
    var engine = GestureEngine(width: 1000, height: 1000)
    _ = engine.process([finger(0.2, 0.2)], time: 0)
    _ = engine.process([finger(0.3, 0.2)], time: 0.1)
    try expect(
        engine.process([finger(1, 0.3, 0.2), finger(2, 0.5, 0.2), finger(3, 0.7, 0.2)], time: 0.2) == [
            .up(Point(x: 300, y: 200))
        ])
    try expect(engine.process([], time: 0.3).isEmpty)
}

func lateSecondFingerWithinSettleWindowScrollsInsteadOfDragging() throws {
    var engine = GestureEngine(width: 1000, height: 1000)
    _ = engine.process([finger(1, 0.4, 0.5)], time: 0)
    // The first finger moves past the drag threshold before the second lands.
    try expect(engine.process([finger(1, 0.4, 0.52)], time: 0.02).isEmpty)
    _ = engine.process([finger(1, 0.4, 0.52), finger(2, 0.6, 0.52)], time: 0.04)
    let actions = engine.process([finger(1, 0.4, 0.55), finger(2, 0.6, 0.55)], time: 0.1)
    try expect(actions.first == .scroll(Point(x: 500, y: 520), dx: 0, dy: 0, phase: .began))
    try expect(!actions.contains { if case .down = $0 { return true } else { return false } })
}

func settledSingleFingerDragPressesWhereItLanded() throws {
    var engine = GestureEngine(width: 1000, height: 1000)
    _ = engine.process([finger(0.5, 0.5)], time: 0)
    try expect(engine.process([finger(0.52, 0.5)], time: 0.02).isEmpty)
    try expect(
        engine.process([finger(0.53, 0.5)], time: 0.06) == [.down(Point(x: 500, y: 500)), .drag(Point(x: 530, y: 500))])
    try expect(engine.process([], time: 0.2) == [.up(Point(x: 530, y: 500))])
}

func flickInsideSettleWindowStillDrags() throws {
    var engine = GestureEngine(width: 1000, height: 1000)
    _ = engine.process([finger(0.5, 0.5)], time: 0)
    _ = engine.process([finger(0.53, 0.5)], time: 0.02)
    try expect(
        engine.process([], time: 0.03) == [
            .down(Point(x: 500, y: 500)), .drag(Point(x: 530, y: 500)), .up(Point(x: 530, y: 500)),
        ])
}

func zeroSettleDelayDragsImmediately() throws {
    var engine = GestureEngine(width: 1000, height: 1000, options: GestureOptions(fingerSettleDelay: 0))
    _ = engine.process([finger(0.5, 0.5)], time: 0)
    try expect(
        engine.process([finger(0.52, 0.5)], time: 0.01) == [.down(Point(x: 500, y: 500)), .drag(Point(x: 520, y: 500))])
    try expect(
        GestureOptions(fingerSettleDelay: 9).fingerSettleDelay == GestureOptions.fingerSettleDelayRange.upperBound)
    try expect(GestureOptions(fingerSettleDelay: .nan).fingerSettleDelay == GestureOptions.defaultFingerSettleDelay)
}

func smallEarlyMovementDragsButLateWobbleClicks() throws {
    var engine = GestureEngine(width: 1000, height: 1000)
    // 4 pt inside the settle window: a deliberate drag, committed once the window passes.
    _ = engine.process([finger(0.5, 0.5)], time: 0)
    try expect(engine.process([finger(0.504, 0.5)], time: 0.02).isEmpty)
    try expect(
        engine.process([finger(0.505, 0.5)], time: 0.06) == [
            .down(Point(x: 500, y: 500)), .drag(Point(x: 505, y: 500)),
        ])
    try expect(engine.process([], time: 0.1) == [.up(Point(x: 505, y: 500))])
    // The same 4 pt after the window is wobble: still a click.
    _ = engine.process([finger(0.5, 0.5)], time: 1)
    try expect(engine.process([finger(0.504, 0.5)], time: 1.1) == [.move(Point(x: 504, y: 500))])
    try expect(engine.process([], time: 1.2) == [.click(Point(x: 504, y: 500), right: false)])
    // Under 3 pt early stays a tap.
    _ = engine.process([finger(0.5, 0.5)], time: 2)
    _ = engine.process([finger(0.502, 0.5)], time: 2.02)
    try expect(engine.process([], time: 2.1) == [.click(Point(x: 502, y: 500), right: false)])
}
