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

private final class LogRecorder {
    struct Entry: Equatable {
        let priority: AndroidLogPriority
        let tag: String
        let message: String
    }

    var isLoggable = true
    var revealsPrivateValues = false
    var entries: [Entry] = []

    func makeLogger() -> Logger {
        Logger(
            subsystem: "AndroidLoggingTests", category: "logger",
            sink: LogSink(
                revealsPrivateValues: { self.revealsPrivateValues },
                isLoggable: { _, _ in self.isLoggable },
                write: { priority, tag, message in
                    self.entries.append(Entry(priority: priority, tag: tag, message: message))
                }))
    }

    /// The entries one interpolated message and one String value produce at `priority`.
    static func expectedEntries(_ priority: AndroidLogPriority) -> [Entry] {
        [
            Entry(priority: priority, tag: "AndroidLoggingTests/logger", message: "User <private> retried 3"),
            Entry(priority: priority, tag: "AndroidLoggingTests/logger", message: legacyMessage),
        ]
    }
}

private let user = "sample-user"
private let retries = 3
private let legacyMessage = "User \(user)"

struct LoggerTests {
    @Test func testLog() {
        let recorder = LogRecorder()
        let logger = recorder.makeLogger()
        logger.log("User \(user) retried \(retries)")
        logger.log(legacyMessage)
        #expect(recorder.entries == LogRecorder.expectedEntries(.info))
    }

    @Test func testTrace() {
        let recorder = LogRecorder()
        let logger = recorder.makeLogger()
        logger.trace("User \(user) retried \(retries)")
        logger.trace(legacyMessage)
        #expect(recorder.entries == LogRecorder.expectedEntries(.verbose))
    }

    @Test func testDebug() {
        let recorder = LogRecorder()
        let logger = recorder.makeLogger()
        logger.debug("User \(user) retried \(retries)")
        logger.debug(legacyMessage)
        #expect(recorder.entries == LogRecorder.expectedEntries(.debug))
    }

    @Test func testInfo() {
        let recorder = LogRecorder()
        let logger = recorder.makeLogger()
        logger.info("User \(user) retried \(retries)")
        logger.info(legacyMessage)
        #expect(recorder.entries == LogRecorder.expectedEntries(.info))
    }

    @Test func testNotice() {
        let recorder = LogRecorder()
        let logger = recorder.makeLogger()
        logger.notice("User \(user) retried \(retries)")
        logger.notice(legacyMessage)
        #expect(recorder.entries == LogRecorder.expectedEntries(.info))
    }

    @Test func testWarning() {
        let recorder = LogRecorder()
        let logger = recorder.makeLogger()
        logger.warning("User \(user) retried \(retries)")
        logger.warning(legacyMessage)
        #expect(recorder.entries == LogRecorder.expectedEntries(.warn))
    }

    @Test func testError() {
        let recorder = LogRecorder()
        let logger = recorder.makeLogger()
        logger.error("User \(user) retried \(retries)")
        logger.error(legacyMessage)
        #expect(recorder.entries == LogRecorder.expectedEntries(.error))
    }

    @Test func testCritical() {
        let recorder = LogRecorder()
        let logger = recorder.makeLogger()
        logger.critical("User \(user) retried \(retries)")
        logger.critical(legacyMessage)
        #expect(recorder.entries == LogRecorder.expectedEntries(.error))
    }

    @Test func testFault() {
        let recorder = LogRecorder()
        let logger = recorder.makeLogger()
        logger.fault("User \(user) retried \(retries)")
        logger.fault(legacyMessage)
        #expect(recorder.entries == LogRecorder.expectedEntries(.fatal))
    }

    @Test func testLogLevel() {
        let recorder = LogRecorder()
        let logger = recorder.makeLogger()
        logger.log(level: .error, "User \(user) retried \(retries)")
        logger.log(level: .error, legacyMessage)
        #expect(recorder.entries == LogRecorder.expectedEntries(.error))
    }

    @Test func testInfoSkipsFormattingWhenNotLoggable() {
        let recorder = LogRecorder()
        recorder.isLoggable = false
        let logger = recorder.makeLogger()
        final class Payload: CustomStringConvertible {
            var formats = 0
            var description: String {
                formats += 1
                return "payload"
            }
        }
        let payload = Payload()
        logger.info("Payload \(payload, privacy: .public)")
        #expect(payload.formats == 0)
        #expect(recorder.entries.isEmpty)
    }

    @Test func testInfoRevealsPrivateValuesWhenSinkAllows() {
        let recorder = LogRecorder()
        recorder.revealsPrivateValues = true
        let logger = recorder.makeLogger()
        logger.info("User \(user) \(user, privacy: .private(mask: .hash)) \(user, privacy: .sensitive) retried \(retries, privacy: .private)")
        #expect(recorder.entries.map(\.message) == ["User sample-user sample-user <private> retried 3"])
    }

    @Test func testInfoWritesOSLogMessageValueAsIs() {
        let recorder = LogRecorder()
        let logger = recorder.makeLogger()
        let message: OSLogMessage = "User \(user)"
        logger.info(message)
        #expect(recorder.entries.map(\.message) == ["User sample-user"])
    }

    /// Interpolations that compiled when `OSLogMessage` was a `String` keep compiling.
    @Test func testInfoAcceptsImplicitSelfMutatingSelfAndInout() {
        final class Service {
            var count = 1
            func run(_ logger: Logger) { logger.info("count \(count)") }
        }
        struct Counter {
            var count = 2
            mutating func bump(_ logger: Logger) {
                count += 1
                logger.info("count \(count)")
            }
        }
        func log(_ value: inout Int, _ logger: Logger) { logger.info("value \(value)") }

        let recorder = LogRecorder()
        let logger = recorder.makeLogger()
        Service().run(logger)
        var counter = Counter()
        counter.bump(logger)
        var value = 4
        log(&value, logger)
        #expect(recorder.entries.map(\.message) == ["count 1", "count 3", "value 4"])
    }

    /// Interpolations that compiled when `OSLogMessage` was a `String` keep compiling.
    @Test func testInfoAcceptsTryAndAwait() async throws {
        actor Store {
            var value = 5
        }
        func load() throws -> Int { 6 }

        let recorder = LogRecorder()
        let logger = recorder.makeLogger()
        let store = Store()
        logger.info("value \(try load())")
        logger.info("value \(await store.value)")
        #expect(recorder.entries.map(\.message) == ["value 6", "value 5"])
    }

    @Test func testOSLogTypeAndroidPriority() {
        #expect(OSLogType.default.androidPriority == .info)
        #expect(OSLogType.info.androidPriority == .info)
        #expect(OSLogType.debug.androidPriority == .debug)
        #expect(OSLogType.error.androidPriority == .error)
        #expect(OSLogType.fault.androidPriority == .fatal)
        #expect(OSLogType(42).androidPriority == .info)
    }
}
#endif
