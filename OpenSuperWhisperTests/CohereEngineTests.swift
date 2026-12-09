import FluidAudio
import XCTest

@testable import OpenSuperWhisper

/// Cohere Transcribe 2.0 Nano is an opt-in third engine ("cohere"). These tests pin the
/// language mapping (nil = Nano auto-detects), the language list the picker offers, and
/// that the model is never treated as installed (or offered in the menu) without its files.
final class CohereEngineTests: XCTestCase {

    func testSelectedLanguageMapsToCohereLanguage() {
        XCTAssertEqual(CohereEngine.languageHint(for: "en"), .english)
        XCTAssertEqual(CohereEngine.languageHint(for: "de"), .german)
        XCTAssertEqual(CohereEngine.languageHint(for: "ja"), .japanese)
        XCTAssertEqual(CohereEngine.languageHint(for: "ko"), .korean)
    }

    func testAutoAndUncoveredLanguagesAutoDetect() {
        XCTAssertNil(CohereEngine.languageHint(for: "auto"))
        for code in ["ru", "tr", "uk", "ca"] {
            XCTAssertNil(CohereEngine.languageHint(for: code), code)
        }
    }

    func testPickerOffersNanosFourteenLanguagesPlusAuto() {
        let langs = EngineCapabilities.supportedLanguages(engine: "cohere", fluidAudioModelVersion: "")
        XCTAssertEqual(langs.first, "auto")
        XCTAssertEqual(Set(langs.dropFirst()).count, 14)
        // Every offered code must map to a real Cohere language, never silently to auto.
        for code in langs.dropFirst() {
            XCTAssertNotNil(CohereEngine.languageHint(for: code), code)
        }
    }

    func testOnlyNanoIsOffered() {
        XCTAssertEqual(CohereModelStore.model, .transcribe2Nano)
        XCTAssertEqual(SettingsFluidAudioModels.cohereModels.map(\.version), ["nano"])
        XCTAssertEqual(SettingsFluidAudioModels.cohereModels.first?.engine, "cohere")
    }

    func testCatalogOffersNanoOnlyWhenInstalled() {
        XCTAssertEqual(ModelCatalog.cohereModels().isEmpty, !CohereModelStore.isInstalled())
    }
}
