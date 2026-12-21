import XCTest
@testable import HaLowCore

final class SettingsTests: XCTestCase {
    let device = MAC(bytes: [2,0,0,0,0,1])
    func reply(_ field: Setting, _ value: String) -> QueryResult {
        let key = field.query.dropFirst(3).dropLast().uppercased()
        return QueryResult(command: field.query, response: "+\(key):\(value)\r\nOK\r\n",
                           receivedPackets: 1, sourceIPs: [], status: "received")
    }
    func testCommandsAndLostAcknowledgement() throws {
        for (field, old, new, expected) in [
            (Setting.ssid,"old","New_1-2.3","at+ssid=New_1-2.3"),
            (.role,"sta","ap","at+mode=2"), (.role,"ap","sta","at+mode=1"),
            (.bandwidth,"8MHz","2MHz","at+bss_bw=2")] {
            var sent = [String]()
            var values = [old,new]
            let result = try field.apply(from: old, to: new, target: device, read: {
                self.reply(field,values.removeFirst())
            }, send: { sent.append($0); throw ProbeError("lost acknowledgement") })
            XCTAssertEqual(sent,[expected])
            XCTAssertEqual(field.parse(result),new)
        }
    }
    func testValidation() {
        for value in ["", "a\nat+reset", "a\r", "a;b","a,b","x=1","x\0","x ",String(repeating:"a",count:33)] {
            XCTAssertFalse(Setting.ssid.valid(value))
        }
        XCTAssertTrue(Setting.ssid.valid(String(repeating:"a",count:32)))
        XCTAssertFalse(Setting.bandwidth.valid("16MHz"))
        XCTAssertFalse(Setting.role.valid("other"))
        XCTAssertNil(Setting.ssid.parse(reply(.ssid,"foo\r\nOK\r\n+SSID:bar")))
    }
    func testNoWriteOnStaleOrBroadcast() {
        for target in [device, MAC(bytes:Array(repeating:255,count:6)), MAC(bytes:Array(repeating:0,count:6))] {
            XCTAssertThrowsError(try Setting.ssid.apply(from:"old",to:"new",target:target,read:{
                self.reply(.ssid,target == self.device ? "changed" : "old")
            },send:{ _ in XCTFail() }))
        }
    }
    func testNoRetryOnMismatchOrTimeout() {
        for timeout in [true,false] {
            var count = 0
            XCTAssertThrowsError(try Setting.role.apply(from:"sta",to:"ap",target:device,read:{
                if count > 0 && timeout { throw ProbeError("offline") }
                return self.reply(.role,"sta")
            },send:{ _ in count += 1 }))
            XCTAssertEqual(count,1)
        }
    }
}
