import Testing
@testable import MagicBoxKit

@Suite struct MotionTests {
    @Test func crossfadeOnlyForSmallContentWithMotionAllowed() {
        #expect(Motion.shouldCrossfade(bytes: 1_000, reduceMotion: false))
        #expect(!Motion.shouldCrossfade(bytes: 1_000, reduceMotion: true))
        #expect(!Motion.shouldCrossfade(bytes: 300_000, reduceMotion: false))
    }
}
