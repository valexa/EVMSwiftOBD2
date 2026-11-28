@testable import SwiftOBD2
import XCTest

/// ISO 14229 status byte → badge status, using the four codes from a real
/// I-Pace BECM read (P1B48 active, the rest stored from earlier).
final class UDSDTCStatusTests: XCTestCase {
    func testTestFailedIsActive() {
        XCTAssertEqual(ELM327.udsStatus(0x09), .confirmed)   // P1B48: testFailed + confirmed
        XCTAssertEqual(ELM327.udsStatus(0x2F), .confirmed)
    }

    func testConfirmedWithoutTestFailedIsHistorical() {
        XCTAssertEqual(ELM327.udsStatus(0x08), .historical)  // P0AA6 / P304D / U3001
        XCTAssertEqual(ELM327.udsStatus(0x28), .historical)
    }

    func testPendingOnlyIsPending() {
        XCTAssertEqual(ELM327.udsStatus(0x04), .pending)
    }

    func testHistoricalLosesMergeToEveryOtherStatus() {
        for other in [DTCStatus.pending, .confirmed, .permanent] {
            XCTAssertLessThan(DTCStatus.historical.priority, other.priority)
        }
    }

    /// The BECM's `19 02 FF` reply as CANParser delivers it, without the 0x59 service byte. Before
    /// 2026-11-28 `parseUDS19Data` required the 0x59 and returned nothing for every real reply.
    func testBECMListAsTheParserDeliversIt() throws {
        // P0A11-00 (status 09) and P0AA6-00 (status 01): a first frame and one consecutive frame.
        let lines = ["7EC100B5902FF0A1100", "7EC21090AA60001AAAA"]
        let data = try XCTUnwrap(try CANParser(lines, idBits: 11).messages.first?.data)
        let codes = ELM327.parseUDS19Data(data)
        XCTAssertEqual(codes.map(\.code), ["P0A11-00", "P0AA6-00"])
        XCTAssertEqual(codes.map(\.status), [.confirmed, .confirmed])
    }

    func testBECMListWithTheServiceByteStillParses() {
        let data = Data([0x59, 0x02, 0xFF, 0x0A, 0x11, 0x00, 0x08])
        XCTAssertEqual(ELM327.parseUDS19Data(data).map(\.code), ["P0A11-00"])
        XCTAssertEqual(ELM327.parseUDS19Data(data).first?.status, .historical)
    }

    func testARefusalIsNoCodes() {
        XCTAssertTrue(ELM327.parseUDS19Data(Data([0x7F, 0x19, 0x31])).isEmpty)
    }

    /// 40 and 50 are "test not completed": a check that hasn't run, not a fault. Most of the
    /// I-Pace inverters' 19 02 FF entries were these (2026-11-28).
    func testNotCompletedIsNotAFault() {
        XCTAssertFalse(ELM327.isFault(0x40))
        XCTAssertFalse(ELM327.isFault(0x50))
        XCTAssertTrue(ELM327.isFault(0x20))   // failed since last clear
        XCTAssertTrue(ELM327.isFault(0x28))
        let data = Data([0x02, 0xFF, 0x0A, 0x60, 0x13, 0x40, 0x0A, 0x60, 0x28, 0x20])
        XCTAssertEqual(ELM327.parseUDS19Data(data).map(\.code), ["P0A60-28"])
    }

    func testFailedThisCycleIsActive() {
        XCTAssertEqual(ELM327.udsStatus(0x02), .confirmed)
    }
}
