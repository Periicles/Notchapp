import Foundation
import XCTest

/// The system reads the permission prompt from the app bundle's own
/// `InfoPlist.strings`, which only `scripts/package.sh` assembles, so these
/// check the files it copies.
final class PermissionPromptLocalizationTests: XCTestCase {
    private let usageKeys = ["NSCalendarsUsageDescription", "NSCalendarsFullAccessUsageDescription"]

    private let supporting = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent()
        .appendingPathComponent("../../Supporting")
        .standardized

    private func plist(_ path: String) throws -> [String: Any] {
        let data = try Data(contentsOf: supporting.appendingPathComponent(path))
        return try XCTUnwrap(PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any])
    }

    func test_everyDeclaredLocalization_translatesTheCalendarPrompt() throws {
        let languages = try XCTUnwrap(plist("Info.plist")["CFBundleLocalizations"] as? [String])

        for language in languages {
            let strings = try plist("\(language).lproj/InfoPlist.strings")
            for key in usageKeys {
                XCTAssertFalse((strings[key] as? String ?? "").isEmpty, "\(language): \(key)")
            }
        }
    }

    func test_theFrenchPrompt_isNotTheEnglishOne() throws {
        for key in usageKeys {
            let english = try XCTUnwrap(plist("en.lproj/InfoPlist.strings")[key] as? String)
            let french = try XCTUnwrap(plist("fr.lproj/InfoPlist.strings")[key] as? String)

            XCTAssertNotEqual(french, english, key)
        }
    }
}
