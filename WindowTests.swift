import Foundation

@main
struct WindowTests {
    static func main() {
        var state = FollowState()
        func sample(
            _ time: Double, x: Double = 30, width: Double = 1200,
            height: Double = 800, dragging: Bool = false,
            overview: Bool = false, id: Int = 1
        ) -> FollowState.Action {
            let frame = CGRect(x: x, y: 50, width: width, height: height)
            let target = Target(id: id, frame: frame, title: "test")
            return state.observe(
                DesktopSample(target: target, overview: overview), now: time, dragging: dragging)
        }
        precondition(sample(0) == .show)
        precondition(sample(0.01, x: 75, dragging: true) == .show)
        precondition(sample(0.02, x: 150, width: 630, height: 500, dragging: true) == .show)
        precondition(sample(0.03, x: 850, width: 530, height: 390, overview: true) == .hide)
        precondition(sample(1, overview: true) == .hide)
        precondition(sample(2, x: 90) == .wait)
        precondition(sample(2.06) == .wait)
        precondition(sample(2.14) == .wait)
        precondition(sample(2.16) == .show)
        precondition(state.observe(DesktopSample(), now: 3, dragging: false) == .hide)
        precondition(sample(3.4, width: 550, height: 240) == .wait)
        precondition(sample(3.45, width: 1010, height: 700) == .wait)
        precondition(sample(3.48) == .wait)
        precondition(sample(3.60) == .wait)
        precondition(sample(3.62) == .wait)
        precondition(sample(3.655) == .show)
        // A brief full-size frame, a missing frame, then the actual recovery.
        state.suspend(recovering: true)
        precondition(sample(3.67) == .wait)
        precondition(state.observe(DesktopSample(), now: 3.68, dragging: false) == .hide)
        precondition(sample(3.69) == .wait)
        precondition(sample(3.76) == .wait)
        precondition(sample(3.81) == .wait)
        precondition(sample(3.88) == .show)
        precondition(sample(4, id: 2) == .wait)
        precondition(sample(4.10, id: 2) == .show)
        precondition(sample(4.12, x: 66, id: 2) == .show)
        // A shrinking frame without a height change must not move the overlay.
        let early = DesktopSample(
            target: Target(id: 2, frame: CGRect(x: 67, y: 41, width: 1199, height: 800), title: "test"))
        precondition(state.observe(early, now: 4.13, dragging: false) == .wait)
        precondition(state.recovering)
        state.resumed(DesktopSample())
        precondition(sample(5, id: 2) == .wait)
        precondition(sample(5.10, id: 2) == .wait)
        precondition(sample(5.15, id: 2) == .wait)
        precondition(sample(5.18, id: 2) == .show)
        precondition(!state.recovering)
        print("PASS live drag, window switch, overview and minimize recovery")
    }
}
