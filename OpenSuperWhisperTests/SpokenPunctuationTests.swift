import XCTest

@testable import OpenSuperWhisper

/// Spoken punctuation commands ("period", "comma", "new paragraph") become the marks they
/// name, as part of smart formatting. Cover pause-delimited commands, clear unpaused
/// sentence endings, and preservation of literal punctuation/time-period mentions.
final class SpokenPunctuationTests: XCTestCase {

    /// The customer email that reported it (2026-09-29), as the speech model produced it.
    /// Every command converts; every mention of the word ("put a period", "the word
    /// period", "new paragraphs") stays.
    func testCustomerEmail() {
        let raw = "Hey, so I just bought the tool and it seems pretty rad. Period. I will tell "
            + "you that based on using dictation on my phone, I'm in the habit of dictating when "
            + "to use punctuation and paragraph, like new paragraphs, period. And so when I do "
            + "that here in Rhino, it does not remove those, it actually inserts them as words. "
            + "Period. New paragraph: I did not clean up any of this message that I dictated, "
            + "comma, so you can see everything that I'm talking about here, period. New "
            + "paragraph. I get that it would be ideal not to do that. But I wasn't sure if "
            + "there was another way to have Rhino see that I was saying period in order to "
            + "put a period, not to have the word period. Etc."
        let expected = "Hey, so I just bought the tool and it seems pretty rad. I will tell "
            + "you that based on using dictation on my phone, I'm in the habit of dictating when "
            + "to use punctuation and paragraph, like new paragraphs. And so when I do "
            + "that here in Rhino, it does not remove those, it actually inserts them as words."
            + "\n\nI did not clean up any of this message that I dictated, "
            + "so you can see everything that I'm talking about here."
            + "\n\nI get that it would be ideal not to do that. But I wasn't sure if "
            + "there was another way to have Rhino see that I was saying period in order to "
            + "put a period, not to have the word period. Etc."
        XCTAssertEqual(SpokenPunctuation.apply(raw), expected)
    }

    /// Captured from Parakeet with pauses around the commands.
    func testPausedCommands() {
        XCTAssertEqual(
            SpokenPunctuation.apply(
                "Hi Sam comma. New paragraph. The site is live. Period. Thanks exclamation point."),
            "Hi Sam,\n\nThe site is live. Thanks!")
    }

    func testQuestionMarkReplacesTheGuessedMark() {
        XCTAssertEqual(SpokenPunctuation.apply("Is it ready. Question mark."), "Is it ready?")
        XCTAssertEqual(SpokenPunctuation.apply("Is it ready, question mark, the team asked"),
                       "Is it ready? The team asked")
    }

    func testNewLineAndColon() {
        XCTAssertEqual(SpokenPunctuation.apply("Action items. Colon. New line. Review the deck."),
                       "Action items:\nReview the deck.")
    }

    func testCommandAtTheEndOfTheText() {
        XCTAssertEqual(SpokenPunctuation.apply("See you there, period"), "See you there.")
        XCTAssertEqual(SpokenPunctuation.apply("See you there. New paragraph."), "See you there.")
    }

    /// Matt's report: ASR puts a mark AFTER the command, without a pause before it.
    func testUnpausedPeriodAfterSentenceEndings() {
        for (input, expected) in [
            ("See you there period .", "See you there."),
            ("See you there period.", "See you there."),
            ("See you there period", "See you there."),
            ("I will send it tomorrow period. let me know what you think period.",
             "I will send it tomorrow. Let me know what you think."),
            ("Hi Matt comma. Thanks for reporting this period .",
             "Hi Matt, Thanks for reporting this."),
            ("Please fix that period.", "Please fix that."),
            ("Please send it period .", "Please send it."),
            ("I disagree period.", "I disagree."),
        ] {
            let output = SpokenPunctuation.apply(input)
            XCTAssertEqual(output, expected, input)
            XCTAssertEqual(SpokenPunctuation.apply(output), output, "Must be idempotent: " + input)
        }
    }

    /// Matt's follow-up (2026-10-07): a sentence-final "period" after any ordinary word is
    /// the spoken mark, not only after a few known endings.
    func testSentenceFinalPeriodAfterOrdinaryWords() {
        for (input, expected) in [
            ("I had salmon for dinner period", "I had salmon for dinner."),
            ("I had salmon for dinner period.", "I had salmon for dinner."),
            ("I had salmon for dinner period. Then we went home period.",
             "I had salmon for dinner. Then we went home."),
            ("The meeting moved to Friday period", "The meeting moved to Friday."),
        ] {
            let output = SpokenPunctuation.apply(input)
            XCTAssertEqual(output, expected, input)
            XCTAssertEqual(SpokenPunctuation.apply(output), output, "Must be idempotent: " + input)
        }
        for text in [
            "I have math third period.",
            "See you next period.",
            "I'm on my period.",
            "Payment is due within the billing period",
            "We are in peak period.",
        ] {
            XCTAssertEqual(SpokenPunctuation.apply(text), text, text)
        }
    }

    func testSpacedAndRepeatedPauseMarksAreConsumedOnce() {
        for input in ["Thanks . period .", "Thanks. . Period . .", "Thanks... Period.",
                      "Thanks . Period . New paragraph. See you there period ."] {
            let expected = input.contains("paragraph") ? "Thanks.\n\nSee you there." : "Thanks."
            XCTAssertEqual(SpokenPunctuation.apply(input), expected, input)
        }
        XCTAssertEqual(SpokenPunctuation.apply("Is it ready . question mark . ."), "Is it ready?")
        XCTAssertEqual(SpokenPunctuation.apply("First . new line . Second."), "First.\nSecond.")
    }

    func testUnpausedPeriodDoesNotRemoveNounPhrases() {
        for text in [
            "It happened during summer period.",
            "We studied Jurassic period.",
            "Allow sufficient time for recovery period.",
            "Revenue grew over our initial reporting period.",
            "Please wait until the next billing period.",
            "This course covers early modern period.",
            "It happened in that difficult period.",
            "That was a difficult period.",
            "Sales rose during this period.",
            "We budgeted for that period.",
            "Please extend this period.",
            "Please report on this period.",
            "Please report this period.",
            "This is our reporting period.",
            "I meant the word period .",
            "Use a period . .",
            "The Jurassic period. Dinosaurs lived then.",
            "That is an adjustment period.",
            "There is a grace period.",
            "See you there period of time.",
            "See you there period I will call you",
            "How many bugs did we fix this period?",
            "What did we do this period?",
            "These are the numbers we are reporting this period.",
            "We fixed that period.",
            "Is it period?",
            "Thank you period!",
        ] {
            XCTAssertEqual(SpokenPunctuation.apply(text), text, text)
        }
    }

    // MARK: - Prose stays prose

    func testUnpunctuatedWordsStay() {
        for text in [
            "The trial period ended last week.",
            "We offer a grace period.",
            "The waiting period, as you know, is over.",
            "We're launching a new line of products.",
            "We're launching a new line.",
            "Start a new paragraph.",
            "He used a comma.",
            "Is this a question mark?",
            "Remove the word comma, then send it.",
            "Hey so it seems pretty rad period I will tell you",
            "I love the Oxford comma.",
            "His future is a big question mark.",
            "Remove that stray comma.",
            "Add one more comma, then send it.",
        ] {
            XCTAssertEqual(SpokenPunctuation.apply(text), text, text)
        }
    }

    /// The determiner lookback stays inside the clause: "that" ends the previous sentence.
    func testMentionCheckStopsAtTheClause() {
        XCTAssertEqual(SpokenPunctuation.apply("Love that. Sam comma. New paragraph. Bye."),
                       "Love that. Sam,\n\nBye.")
    }

    func testCommandAtTheStartIsLeftAlone() {
        XCTAssertEqual(SpokenPunctuation.apply("Period. That's final."), "Period. That's final.")
    }

    func testDoesNotTouchExistingLineBreaks() {
        XCTAssertEqual(SpokenPunctuation.apply("First line\n\nsecond, comma, third"),
                       "First line\n\nsecond, third")
    }

    /// 2026-12-21 audit: these lost a correctly heard word.
    func testNounUsesKeepTheirWord() {
        for text in [
            "We'll pay it back over the next two-year period.",
            "Growth held up over a twelve to eighteen month period.",
            "We measured twenty-one day period.",
            "He averaged ten points in strong 30 day period.",
            "Sales rose during peak holiday shopping period.",
            "This was typical of Ming dynasty period.",
            "He studies early modern Japan, late Edo period.",
            "Cancer of the stomach, colon, and liver.",
            "Use a semicolon, comma, or dash.",
            "The car came to full stop.",
        ] {
            XCTAssertEqual(SpokenPunctuation.apply(text), text, text)
        }
    }

    func testCommandsNearThoseNounUsesStillWork() {
        let cases = [
            "I lived there for two years period": "I lived there for two years.",
            "I'll be back in two weeks period": "I'll be back in two weeks.",
            "We went shopping period": "We went shopping.",
            "I dictated, comma, and then left": "I dictated, and then left",
            "That is what I want full stop": "That is what I want.",
            "Three things, colon, speed and price": "Three things: speed and price",
        ]
        for (input, expected) in cases {
            XCTAssertEqual(SpokenPunctuation.apply(input), expected, input)
        }
    }
}
