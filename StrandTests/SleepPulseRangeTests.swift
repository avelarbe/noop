import XCTest
import StrandDesign
import WhoopStore
@testable import Strand

final class SleepPulseRangeTests: XCTestCase {
    private let intervals = [
        SleepInterval(stage: .deep, start: 0, end: 90),
        SleepInterval(stage: .rem, start: 90, end: 240)
    ]
    private let samples = [
        HRBucket(ts: 600, bpm: 55, minBpm: 51, maxBpm: 60),
        HRBucket(ts: 660, bpm: 82, minBpm: 67, maxBpm: 91),
        HRBucket(ts: 720, bpm: 65, minBpm: 62, maxBpm: 70),
        HRBucket(ts: 780, bpm: 71, minBpm: 63, maxBpm: 79)
    ]

    func testStageIncludesOnlyWholeMinutesAndUsesSampleExtremes() throws {
        let rem = try XCTUnwrap(SleepPulseRange(buckets: samples, intervals: intervals,
                                                onset: 600, end: 840, stage: .rem))
        XCTAssertEqual(rem.minimum, 62)
        XCTAssertEqual(rem.mean, 68)
        XCTAssertEqual(rem.maximum, 79)
        XCTAssertNil(SleepPulseRange.stage(at: 60, intervals: intervals))
        XCTAssertEqual(SleepPulseRange.stage(at: 90, intervals: intervals), .rem)
        XCTAssertNil(SleepPulseRange.stage(at: 240, intervals: intervals))
    }

    func testWholeNightIncludesTransitionsButRejectsWeakAndOutOfWindowMinutes() throws {
        let extra = [HRBucket(ts: 540, bpm: 40, minBpm: 37, maxBpm: 46),
                     HRBucket(ts: 840, bpm: 124, minBpm: 120, maxBpm: 130, conf: 0.2),
                     HRBucket(ts: 900, bpm: 110, minBpm: 99, maxBpm: 115)]
        let night = try XCTUnwrap(SleepPulseRange(buckets: samples + extra, intervals: intervals,
                                                  onset: 600, end: 930, stage: nil))
        XCTAssertEqual(night.minimum, 51)
        XCTAssertEqual(night.mean, 68.25)
        XCTAssertEqual(night.maximum, 91)
    }

    func testMissingStageHasNoReading() {
        XCTAssertNil(SleepPulseRange(buckets: samples, intervals: [], onset: 600, end: 840, stage: .deep))
        XCTAssertNil(SleepPulseRange(buckets: samples, intervals: intervals, onset: 600, end: 840, stage: .light))
        XCTAssertNil(SleepPulseRange(buckets: [], intervals: intervals, onset: 600, end: 840, stage: nil))
    }
}
