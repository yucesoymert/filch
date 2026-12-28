import Foundation
import Testing
@testable import Filch

/// Pulled, held and let go: he comes out with the paper, never runs into the title below, and is gone at the end.
@Test func pulledMarkStaysOnItsStageAndLeaves() {
    var rig = PullRig(), pull = 0.0
    #expect(rig.foot < 0) // hidden at rest
    for frame in 0..<180 {
        let held = frame < 120
        pull = held ? min(pull + 1.5, 75) : pull * 0.8
        rig.step(1 / 60, hand: CGPoint(x: held ? 1 : 0, y: pull), held: held)
        #expect(rig.foot < PullMark.margin + pull)
        if frame == 119 { #expect(rig.foot > PullRig.length * 2) } // pulled long
    }
    #expect(rig.foot < 0)
}
