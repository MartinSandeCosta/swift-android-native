//===----------------------------------------------------------------------===//
//
// This source file is part of the SwiftAndroidNative open source project
//
// Copyright (c) 2024-2026 Skip.dev and SwiftAndroidNative project authors
// Licensed under Apache License v2.0
//
// See LICENSE.txt for license information
// See CONTRIBUTORS.txt for the list of SwiftAndroidNative project authors
//
// SPDX-License-Identifier: Apache-2.0
//
//===----------------------------------------------------------------------===//

#if !canImport(os)
import Testing
@testable import AndroidLogging

struct AndroidLogMessageTests {
    @Test func testAppendInterpolationAutoShowsOnlyNumbersAndBooleans() {
        let user = "sample-user"
        let count = 503
        let elapsed = 0.25
        let retrying = true
        let optionalCount: Int? = 503
        let erasedCount: Any = 503
        let message: AndroidLogMessage = "HTTP \(count) after \(elapsed), retrying \(retrying) for \(user) \(optionalCount) \(erasedCount)"
        #expect(message.text(revealingPrivateValues: false) == "HTTP 503 after 0.250000, retrying true for <private> <private> <private>")
    }

    @Test func testAppendInterpolationAppliesExplicitPrivacy() {
        let user = "sample-user"
        let count = 503
        let message: AndroidLogMessage = """
            \(user, privacy: .public) \(count, privacy: .private) \(count, privacy: .sensitive) \
            \(user, privacy: .private(mask: .none)) \(count, privacy: .auto(mask: .hash))
            """
        #expect(message.text(revealingPrivateValues: false) == "sample-user <private> <private> <private> 503")
    }

    @Test func testAppendInterpolationHashMaskHashesFormattedValue() {
        let user = "sample-user"
        let count = 503
        let message: AndroidLogMessage = """
            \(user, privacy: .private(mask: .hash)) \(user, privacy: .sensitive(mask: .hash)) \
            \(user, privacy: .auto(mask: .hash)) \(count, privacy: .private(mask: .hash))
            """
        let userHash = "<mask.hash: '\(maskHash(user))'>"
        #expect(message.text(revealingPrivateValues: false) == "\(userHash) \(userHash) \(userHash) <mask.hash: '\(maskHash("503"))'>")
    }

    @Test func testMaskHash() {
        #expect(maskHash("sample-user") == maskHash("sample-user"))
        #expect(maskHash("sample-user") != maskHash("503"))
        #expect(maskHash("sample-user").count == 32)
        #expect(maskHash("sample-user").allSatisfy { $0.isHexDigit })
    }

    @Test func testAppendInterpolationFormatsFloatingPointLikePrintf() {
        let message: AndroidLogMessage = """
            \(Double.pi) \(1e20) \(-0.0) \(Double.nan) \(-Double.infinity) \(Float(0.1)) \(1e-7) \(Float16(3.25))
            """
        #expect(message.text(revealingPrivateValues: false) == "3.141593 100000000000000000000.000000 -0.000000 nan -inf 0.100000 0.000000 3.250000")
    }

    @Test func testAppendInterpolationEvaluatesEveryValueOnce() {
        var evaluations = 0

        func identifier() -> Int {
            evaluations += 1
            return 42
        }

        let message: AndroidLogMessage = "Identifier \(identifier(), privacy: .private) \(identifier())"
        #expect(evaluations == 2)
        #expect(message.text(revealingPrivateValues: false) == "Identifier <private> 42")
        #expect(evaluations == 2)
    }

    @Test func testTextRevealingPrivateValuesShowsAllButSensitiveValues() {
        let user = "sample-user"
        let optionalCount: Int? = 503
        let message: AndroidLogMessage = """
            \(user) \(optionalCount) \(user, privacy: .private) \(user, privacy: .sensitive) \
            \(user, privacy: .sensitive(mask: .hash))
            """
        #expect(
            message.text(revealingPrivateValues: true)
                == "sample-user Optional(503) sample-user <private> <mask.hash: '\(maskHash(user))'>")
    }

    @Test func testTextFormatsOnlyShownAndHashedValues() {
        final class Payload: CustomStringConvertible {
            var formats = 0
            var description: String {
                formats += 1
                return "payload"
            }
        }
        let redacted = Payload()
        let shown = Payload()
        let hashed = Payload()
        let message: AndroidLogMessage = "\(redacted) \(shown, privacy: .public) \(hashed, privacy: .private(mask: .hash))"
        #expect(message.text(revealingPrivateValues: false) == "<private> payload <mask.hash: '\(maskHash("payload"))'>")
        #expect([redacted.formats, shown.formats, hashed.formats] == [0, 1, 1])
    }

    @Test func testFormatFixed() {
        #expect(formatFixed(-Double.greatestFiniteMagnitude).count == 317)
        #expect(formatFixed(-Double.greatestFiniteMagnitude).hasSuffix(".000000"))
    }
}
#endif
