import XCTest
@testable import OpenSuperWhisper

final class DictationFormattingTests: XCTestCase {
    func testLegacyOptOutAndFormatOnlyInClaude() async {
        let prefs = AppPreferences.shared
        let keys = ["aiPostProcessingEnabled", "formatOnlyEnabled", "whisperLanguage", "verbatimInAIApps",
                    "smartFormattingEnabled"]
        let saved = keys.map { DefaultsStore.current.object(forKey: $0) }
        defer {
            for (key, value) in zip(keys, saved) { DefaultsStore.current.set(value, forKey: key) }
        }
        DefaultsStore.current.removeObject(forKey: "formatOnlyEnabled")
        prefs.aiPostProcessingEnabled = false
        prefs.whisperLanguage = "it"
        prefs.verbatimInAIApps = true
        prefs.smartFormattingEnabled = true
        let input = "Paola ha detto apri virgolette arrivo domani chiudi virgolette e poi è uscita."
        let claude = "com.anthropic.claudefordesktop"
        XCTAssertEqual(prefs.cleanupMode, .verbatim)
        let raw = await LLMPostProcessor.process(input, bundleID: claude)
        XCTAssertEqual(raw, input)
        prefs.cleanupMode = .formatOnly
        XCTAssertFalse(prefs.aiPostProcessingEnabled)
        XCTAssertFalse(CleanupOffer.shouldShow)
        let formatted = await LLMPostProcessor.process(input, bundleID: claude)
        XCTAssertEqual(formatted, "Paola ha detto “arrivo domani” e poi è uscita.")
        prefs.cleanupMode = .ai
        XCTAssertTrue(prefs.aiPostProcessingEnabled)
        let protected = await LLMPostProcessor.process(input, bundleID: claude)
        XCTAssertEqual(protected, input)
        // AI apps skip the model, but Italian spoken punctuation still converts.
        let spoken = await LLMPostProcessor.process("Ci vediamo domani virgola alle nove punto", bundleID: claude)
        XCTAssertEqual(spoken, "Ci vediamo domani, alle nove.")
        prefs.cleanupMode = .verbatim
        XCTAssertEqual(prefs.cleanupMode, .verbatim)
    }

    func testItalianListPreservesLabelsAndItemWords() {
        let input = "Ecco la lista della spesa. Primo, comprare il pane. Secondo, prendere il latte. Terzo, comprare le mele."
        let output = DictationFormatting.apply(input, language: "it")
        XCTAssertEqual(output, "Ecco la lista della spesa.\n- Primo, comprare il pane.\n- Secondo, prendere il latte.\n- Terzo, comprare le mele.")
        XCTAssertEqual(DictationFormatting.apply(output, language: "it"), output)
        XCTAssertEqual(DictationFormatting.apply("Punto elenco Pane. Punto elenco Latte.", language: "it"),
                       "- Pane.\n- Latte.")
    }

    func testSpokenItalianPunctuation() {
        let input = "Ciao Marco virgola come stai punto a capo ti scrivo per la riunione di domani punto"
        XCTAssertEqual(DictationFormatting.apply(input, language: "it"),
                       "Ciao Marco, come stai.\nTi scrivo per la riunione di domani.")
        XCTAssertEqual(DictationFormatting.apply("Tutto bene punto interrogativo nuovo paragrafo sì punto", language: "it"),
                       "Tutto bene?\n\nSì.")
        XCTAssertTrue(ContextCasing.endsWithSpokenMark("Ci vediamo punto.", language: "it"))
        XCTAssertFalse(ContextCasing.endsWithSpokenMark("Ecco il punto.", language: "it"))
    }

    func testNoLiteralLossOrCrossLanguageCommands() {
        for input in ["È a capo del team.", "A questo punto, prova di nuovo.",
                      "La parola virgola non è un comando.", "Ho vinto due punti.",
                      "Il valore è tre virgola cinque.", "Scrivi un nuovo paragrafo.",
                      "Il primo, secondo me, è perfetto.", "Il punto di vista di Marco.",
                      "Ha detto apri virgolette senza finire."] {
            XCTAssertEqual(DictationFormatting.apply(input, language: "it"), input)
        }
        XCTAssertEqual(DictationFormatting.apply("Ciao virgola Sara punto", language: "es"), "Ciao virgola Sara punto")
    }

    func testEnglishAndExistingLineBreaks() {
        XCTAssertEqual(DictationFormatting.apply("Paola ha detto: Arrivo domani.", language: "it"),
                       "Paola ha detto: “Arrivo domani.”")
        XCTAssertEqual(DictationFormatting.apply("Paola ha detto che arriva domani.", language: "it"),
                       "Paola ha detto che arriva domani.")
        XCTAssertEqual(DictationFormatting.apply("A. New paragraph. B.", language: "en"), "A.\n\nB.")
        XCTAssertEqual(DictationFormatting.apply("She said open quote hello close quote.", language: "en"), "She said “hello”.")
        XCTAssertEqual(DictationFormatting.apply("Bullet Bread. Bullet Milk.", language: "en"), "- Bread.\n- Milk.")
        XCTAssertEqual(DictationFormatting.apply("Alpha\n\nBeta\nGamma", language: "it"), "Alpha\n\nBeta\nGamma")
    }

    func testLongItalianProseGetsParagraphsWithoutDroppingWords() {
        let input = (1...12).map { "Il documento numero \($0) è ancora in attesa di approvazione." }.joined(separator: " ")
        let output = DictationFormatting.apply(input, language: "it")
        XCTAssertTrue(output.contains("\n\n"))
        XCTAssertEqual(output.replacingOccurrences(of: "\n\n", with: " "), input)
    }

    func testWhisperWindowAlignmentIsIndependentOfDisplayedTimestamps() {
        XCTAssertFalse(WhisperEngine.needsTimestamps(sampleCount: 30 * 16_000, show: false))
        XCTAssertTrue(WhisperEngine.needsTimestamps(sampleCount: 30 * 16_000 + 1, show: false))
        XCTAssertTrue(WhisperEngine.needsTimestamps(sampleCount: 16_000, show: true))
    }

    func testItalianResourcesAndCalibration() throws {
        let path = try XCTUnwrap(Bundle.main.path(forResource: "it", ofType: "lproj"))
        let italian = try XCTUnwrap(Bundle(path: path))
        for (key, expected) in ["Dictation": "Dettatura", "Models": "Modelli", "Output": "Testo",
                                "History & Privacy": "Cronologia e privacy", "Advanced": "Avanzate",
                                "Format only": "Solo formattazione", "App language": "Lingua dell’app"] {
            XCTAssertEqual(italian.localizedString(forKey: key, value: nil, table: nil), expected)
        }
        let sentences = PunctuationCalibration.sentences(for: "it-IT")
        XCTAssertEqual(sentences.count, 4)
        XCTAssertTrue(sentences.allSatisfy { $0.language == "it" })
    }
}
