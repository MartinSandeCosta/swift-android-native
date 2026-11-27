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

struct AndroidLoggingPrivacyTests {
    @Test func testMessageFormatting() {
        let user = "sample-user"
        let count = 503
        let elapsed = 0.25
        let retrying = true
        let optionalCount: Int? = 503
        let erasedCount: Any = 503
        let message: AndroidLogMessage = "HTTP \(count) after \(elapsed), retrying \(retrying) for \(user) (\(user, privacy: .public))"
        #expect(message.text == "HTTP 503 after 0.25, retrying true for <private> (sample-user)")

        let privateNumbers: AndroidLogMessage = "\(optionalCount) \(erasedCount) \(count, privacy: .private)"
        #expect(privateNumbers.text == "<private> <private> <private>")
    }

    @Test func testLoggerOverloadsOptInToPrivacy() {
        let logger = Logger(subsystem: "AndroidLoggingTests", category: "privacy")
        var evaluations = 0

        func user() -> String {
            evaluations += 1
            return "sample-user"
        }

        logger.log("User \(user(), privacy: .auto)")
        logger.debug("User \(user(), privacy: .auto)")
        logger.error("User \(user(), privacy: .private)")
        logger.log(level: .error, "User \(user(), privacy: .auto)")
        #expect(evaluations == 0)

        logger.info("User \(user(), privacy: .public)")
        #expect(evaluations == 1)
    }

    @Test func testPreformattedStringsRemainAccepted() {
        let logger = Logger(subsystem: "AndroidLoggingTests", category: "privacy")
        let text: String = "User sample-user"
        let legacyMessage: OSLogMessage = text
        let roundTrip: String = legacyMessage
        #expect(roundTrip == text)
        let log: (String) -> Void = logger.log
        let error = logger.error
        log(legacyMessage)
        error(legacyMessage)
        logger.log(level: .error, legacyMessage)

        let message = AndroidLogMessage(text)
        #expect(message.text == text)
        logger.log(message)
    }

    @Test func testLegacyInterpolationsRemainPublic() {
        let logger = Logger(subsystem: "AndroidLoggingTests", category: "privacy")
        var evaluations = 0

        func user() -> String {
            evaluations += 1
            return "sample-user"
        }

        logger.log("User \(user())")
        logger.debug("User \(user())")
        logger.error("User \(user())")
        logger.log(level: .error, "User \(user())")
        #expect(evaluations == 4)
    }

    @Test func testExplicitPrivacySkipsNumericExpression() {
        var evaluations = 0

        func identifier() -> Int {
            evaluations += 1
            return 42
        }

        let message: AndroidLogMessage = "Identifier \(identifier(), privacy: .private)"
        #expect(message.text == "Identifier <private>")
        #expect(evaluations == 0)
    }
}
#endif
