import Testing
@testable import Bilhetes

struct AutoRetractPolicyTests {
    typealias Situation = AutoRetractPolicy.Situation

    @Test func foldsWhenThePointerLeavesAnUnpinnedGroup() {
        #expect(AutoRetractPolicy.shouldRetract(Situation()))
    }

    @Test func neverFoldsWhenPinned() {
        #expect(!AutoRetractPolicy.shouldRetract(Situation(keepOnTop: true)))
        #expect(!AutoRetractPolicy.watchesPointer(Situation(keepOnTop: true)))
    }

    @Test func staysOpenWhileThePointerIsOver() {
        #expect(!AutoRetractPolicy.shouldRetract(Situation(pointerInside: true)))
    }

    @Test func staysOpenWhileInUse() {
        #expect(!AutoRetractPolicy.shouldRetract(Situation(isBusy: true)))
    }

    @Test func staysOpenAfterOpeningByHandUntilThePointerComes() {
        #expect(!AutoRetractPolicy.shouldRetract(Situation(isArmed: false)))
    }

    @Test func doesNothingWhenAlreadyFoldedOrMinimized() {
        #expect(!AutoRetractPolicy.shouldRetract(Situation(isRetracted: true)))
        #expect(!AutoRetractPolicy.shouldRetract(Situation(isMinimized: true)))
        #expect(!AutoRetractPolicy.watchesPointer(Situation(isRetracted: true)))
        #expect(!AutoRetractPolicy.watchesPointer(Situation(isMinimized: true)))
        #expect(AutoRetractPolicy.watchesPointer(Situation()))
    }

    @Test func onlyAFoldedGroupOpensOnHover() {
        #expect(AutoRetractPolicy.shouldExpandOnHover(Situation(isRetracted: true)))
        #expect(!AutoRetractPolicy.shouldExpandOnHover(Situation()))
        // Minimized with the yellow button: only a click brings it back.
        #expect(!AutoRetractPolicy.shouldExpandOnHover(Situation(isMinimized: true)))
        #expect(!AutoRetractPolicy.shouldExpandOnHover(Situation(isMinimized: true, isRetracted: true)))
    }

    @Test func waitsLongerToFoldThanToOpen() {
        #expect(AutoRetractPolicy.retractDelay > AutoRetractPolicy.expandDelay)
    }
}
