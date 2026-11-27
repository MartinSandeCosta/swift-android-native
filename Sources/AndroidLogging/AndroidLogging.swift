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

#if os(Android)
import Android
import AndroidNDK
#endif

#if canImport(os)
@_exported import OSLog
#else
/// https://developer.android.com/ndk/reference/group/logging
public struct Logger: @unchecked Sendable {
    public let subsystem: String
    public let category: String
    let tag: String
    let sink: LogSink

    /// Creates a logger for logging to the default subsystem.
    public init() {
        self.init(subsystem: "", category: "")
    }

    /// Creates a custom logger for logging to a specific subsystem and category.
    public init(subsystem: String, category: String) {
        self.init(subsystem: subsystem, category: category, sink: .platform)
    }

    init(subsystem: String, category: String, sink: LogSink) {
        self.subsystem = subsystem
        self.category = category
        self.tag = subsystem.isEmpty && category.isEmpty ? "" : (subsystem + "/" + category)
        self.sink = sink
    }

    public func log(_ message: AndroidLogMessage) {
        write(.info, message)
    }

    public func trace(_ message: AndroidLogMessage) {
        write(.verbose, message)
    }

    public func debug(_ message: AndroidLogMessage) {
        write(.debug, message)
    }

    public func info(_ message: AndroidLogMessage) {
        write(.info, message)
    }

    public func notice(_ message: AndroidLogMessage) {
        write(.info, message)
    }

    public func warning(_ message: AndroidLogMessage) {
        write(.warn, message)
    }

    public func error(_ message: AndroidLogMessage) {
        write(.error, message)
    }

    public func critical(_ message: AndroidLogMessage) {
        write(.error, message)
    }

    public func fault(_ message: AndroidLogMessage) {
        write(.fatal, message)
    }

    public func log(level type: OSLogType, _ message: AndroidLogMessage) {
        write(type.androidPriority, message)
    }

    /// Formats the message only when liblog would write it at this priority, which on Android 11
    /// and later depends on the minimum level and the `log.tag` system property.
    private func write(_ priority: AndroidLogPriority, _ message: @autoclosure () -> String) {
        guard sink.isLoggable(priority, tag) else { return }
        sink.write(priority, tag, message())
    }

    private func write(_ priority: AndroidLogPriority, _ message: AndroidLogMessage) {
        write(priority, message.text(revealingPrivateValues: sink.revealsPrivateValues()))
    }
}

// Darwin only accepts string literals. These overloads keep Android code that passes a String
// value compiling, and write that value as-is. They are generic because a disfavored String
// overload still wins over AndroidLogMessage when the level is an implicit member, as in
// `log(level: .error, "...")`.
extension Logger {
    @_disfavoredOverload
    public func log<Message: StringProtocol>(_ message: Message) {
        write(.info, String(message))
    }

    @_disfavoredOverload
    public func trace<Message: StringProtocol>(_ message: Message) {
        write(.verbose, String(message))
    }

    @_disfavoredOverload
    public func debug<Message: StringProtocol>(_ message: Message) {
        write(.debug, String(message))
    }

    @_disfavoredOverload
    public func info<Message: StringProtocol>(_ message: Message) {
        write(.info, String(message))
    }

    @_disfavoredOverload
    public func notice<Message: StringProtocol>(_ message: Message) {
        write(.info, String(message))
    }

    @_disfavoredOverload
    public func warning<Message: StringProtocol>(_ message: Message) {
        write(.warn, String(message))
    }

    @_disfavoredOverload
    public func error<Message: StringProtocol>(_ message: Message) {
        write(.error, String(message))
    }

    @_disfavoredOverload
    public func critical<Message: StringProtocol>(_ message: Message) {
        write(.error, String(message))
    }

    @_disfavoredOverload
    public func fault<Message: StringProtocol>(_ message: Message) {
        write(.fatal, String(message))
    }

    @_disfavoredOverload
    public func log<Message: StringProtocol>(level type: OSLogType, _ message: Message) {
        write(type.androidPriority, String(message))
    }
}

/// Mirrors `android_LogPriority` so the level mapping builds and is tested on every platform.
enum AndroidLogPriority: Int32, Sendable {
    case verbose = 2
    case debug = 3
    case info = 4
    case warn = 5
    case error = 6
    case fatal = 7

    /// The priority letter Logcat prints.
    var letter: String {
        switch self {
        case .verbose: return "V"
        case .debug: return "D"
        case .info: return "I"
        case .warn: return "W"
        case .error: return "E"
        case .fatal: return "F"
        }
    }
}

/// Where a `Logger` sends its messages.
struct LogSink {
    /// Whether redacted values are written as-is, as Xcode's console shows them on Darwin.
    let revealsPrivateValues: () -> Bool
    let isLoggable: (_ priority: AndroidLogPriority, _ tag: String) -> Bool
    let write: (_ priority: AndroidLogPriority, _ tag: String, _ message: String) -> Void

    #if os(Android)
    static var platform: LogSink {
        LogSink(
            revealsPrivateValues: { swift_android_is_debuggable() != 0 },
            isLoggable: { priority, tag in
                // Before API 30 every message is formatted and liblog filters it.
                guard #available(Android 30, *) else { return true }
                return __android_log_is_loggable(priority.rawValue, tag, AndroidLogPriority.verbose.rawValue) != 0
            },
            write: { priority, tag, message in
                guard #available(Android 30, *) else {
                    __android_log_write(priority.rawValue, tag, message)
                    return
                }
                // Unlike `__android_log_write`, this skips the loggability check `isLoggable` did.
                tag.withCString { tag in
                    message.withCString { text in
                        var logMessage = __android_log_message(
                            struct_size: MemoryLayout<__android_log_message>.size,
                            buffer_id: Int32(LOG_ID_MAIN.rawValue),
                            priority: priority.rawValue,
                            tag: tag,
                            file: nil,
                            line: 0,
                            message: text)
                        __android_log_write_log_message(&logMessage)
                    }
                }
            })
    }
    #else
    static var platform: LogSink {
        LogSink(
            revealsPrivateValues: { false },
            isLoggable: { _, _ in true },
            write: { priority, tag, message in
                print("\(priority.letter)/\(tag): \(message)")
            })
    }
    #endif
}

//extension OSLog.Category {
//    public static let dynamicTracing: OSLog.Category
//    public static let dynamicStackTracing: OSLog.Category
//}

extension OSLogType {
    /// The Logcat priority for this level. `.default` and unknown levels use INFO, matching
    /// `Logger.log(_:)`, because Logcat discards messages written at ANDROID_LOG_DEFAULT.
    var androidPriority: AndroidLogPriority {
        switch self {
        case .debug: return .debug
        case .error: return .error
        case .fault: return .fatal
        default: return .info
        }
    }
}

public struct OSLogType: Equatable, RawRepresentable {
    public let rawValue: UInt8

    public init(_ rawValue: UInt8) {
        self.rawValue = rawValue
    }

    public init(rawValue: UInt8) {
        self.rawValue = rawValue
    }
}

extension OSLogType {
    public static let `default`: OSLogType = OSLogType(0x00)
    public static let info: OSLogType = OSLogType(0x01)
    public static let debug: OSLogType = OSLogType(0x02)
    public static let error: OSLogType = OSLogType(0x10)
    public static let fault: OSLogType = OSLogType(0x11)
}
#endif
