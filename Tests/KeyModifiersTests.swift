import CoreGraphics
import Testing

@testable import Hankaku

@Suite("KeyModifiers")
struct KeyModifiersTests {

    @Test("CGEventFlagsから必要な修飾キーだけを写す")
    func ignoresOtherFlags() {
        let flags: CGEventFlags = [.maskShift, .maskCommand, .maskAlphaShift]
        #expect(KeyModifiers(eventFlags: flags) == [.shift, .command])
    }

    @Test("5つの修飾キーをすべて写す")
    func allModifiers() {
        let flags: CGEventFlags = [.maskShift, .maskControl, .maskAlternate, .maskCommand, .maskSecondaryFn]
        #expect(KeyModifiers(eventFlags: flags) == [.shift, .control, .option, .command, .function])
    }
}
