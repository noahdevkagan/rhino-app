import XCTest
@testable import OpenSuperWhisper

final class FillerWordsTests: XCTestCase {
    private func strip(_ text: String) -> String {
        text.replacingOccurrences(of: AppPreferences.defaultFillerWordsPattern, with: "",
                                  options: [.regularExpression, .caseInsensitive])
    }

    func testFillersGo() {
        let cases = ["Um, so I think uh we should": "so I think we should",
                     "Er, maybe er tomorrow": "maybe tomorrow",
                     "Uh huh, that works": "that works",
                     "Uh-huh, that works": "that works",
                     "Hmm, mm, okay": "okay",
                     "I said UM no": "I said no"]
        for (input, expected) in cases {
            XCTAssertEqual(strip(input), expected, input)
        }
    }

    /// 2026-12-21 audit: "5 mm wide" came out "5 wide".
    func testRealWordsStay() {
        for text in ["It is 5 mm wide", "cut it to 12 mm, then sand it", "about five mm thick",
                     "She is in the ER now", "uh-oh, it broke"] {
            XCTAssertEqual(strip(text), text, text)
        }
    }
}
