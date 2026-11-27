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

import Testing
@testable import AndroidLogging // On Apple platforms this exposes the system OSLog.

struct AndroidLoggingTests {
    @Test func testOSLogAPI() {
        let emptyLogger = Logger()
        emptyLogger.info("Android logger test: empty message")

        let logger = Logger(subsystem: "AndroidLoggingTests", category: "test")

        logger.log("Android logger test: LOG message")

        logger.trace("Android logger test: TRACE message")
        logger.debug("Android logger test: DEBUG message")
        logger.info("Android logger test: INFO message")
        logger.notice("Android logger test: NOTICE message")
        logger.warning("Android logger test: WARNING message")
        logger.error("Android logger test: ERROR message")
        logger.critical("Android logger test: CRITICAL message")

        logger.log(level: OSLogType.default, "Android logger test: DEFAULT message")
        logger.log(level: OSLogType.info, "Android logger test: INFO message")
        logger.log(level: OSLogType.debug, "Android logger test: DEBUG message")
        logger.log(level: OSLogType.error, "Android logger test: ERROR message")
        logger.log(level: OSLogType.fault, "Android logger test: FAULT message")
    }

    @Test func testPrivacyAwareCalls() {
        let logger = Logger(subsystem: "AndroidLoggingTests", category: "privacy")
        let userID = "sample-user"
        let status = 503

        logger.log("Request failed for user \(userID, privacy: .private)")
        logger.debug("HTTP status \(status)")
        logger.error("Request failed for user \(userID, privacy: .private)")
        logger.log(level: .error, "Request failed for user \(userID, privacy: .private)")
    }

    #if !canImport(os)
    @Test func testMessageFormatting() {
        let userID = "sample-user"
        let status = 503
        let message: OSLogMessage = "HTTP \(status) for \(userID) (\(userID, privacy: .public))"
        #expect(message.text == "HTTP 503 for <private> (sample-user)")
    }

    @Test func testOverloadsApplyPrivacyAndAcceptPreformattedStrings() {
        let logger = Logger(subsystem: "AndroidLoggingTests", category: "privacy")
        var descriptions = 0
        struct Probe: CustomStringConvertible {
            let describe: () -> String

            var description: String {
                describe()
            }
        }
        let value = Probe {
            descriptions += 1
            return "sample-user"
        }

        logger.log("User \(value)")
        logger.debug("User \(value)")
        logger.error("User \(value, privacy: .private)")
        logger.log(level: .error, "User \(value)")
        #expect(descriptions == 0)

        let preformatted = "User \(value)"
        logger.log(preformatted)
        logger.log(level: .error, preformatted)
        let log: (String) -> Void = logger.log
        log(preformatted)
        #expect(descriptions == 1)
    }

    @Test func testExplicitPrivacySkipsEvaluation() {
        let logger = Logger(subsystem: "AndroidLoggingTests", category: "privacy")
        var evaluated = false
        func userID() -> String {
            evaluated = true
            return "sample-user"
        }

        let message: OSLogMessage = "User \(userID(), privacy: .private)"
        #expect(message.text == "User <private>")
        logger.log("User \(userID(), privacy: .private)")
        #expect(!evaluated)
    }
    #endif
}
