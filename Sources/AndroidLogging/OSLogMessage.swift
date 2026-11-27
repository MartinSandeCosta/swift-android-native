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
#if canImport(Android)
import Android
#elseif canImport(Glibc)
import Glibc
#elseif canImport(Musl)
import Musl
#elseif canImport(WASILibc)
import WASILibc
#elseif canImport(ucrt)
import ucrt
#endif

/// Kept as `String` so code written against earlier versions, which stores, forwards or prints
/// messages as strings, keeps compiling and behaving the same. Messages written as literals at
/// the call site are `AndroidLogMessage`s and get Darwin's privacy handling.
public typealias OSLogMessage = String

/// Controls whether an interpolated value is written to the log or replaced with `<private>`.
public struct OSLogPrivacy: Equatable, Sendable {
    /// How a redacted value is shown in the log.
    public struct Mask: Equatable, Sendable {
        let isHash: Bool

        /// Replaces the value with a hash that is the same for equal values within this process.
        public static let hash = Mask(isHash: true)
        /// Replaces the value with `<private>`.
        public static let none = Mask(isHash: false)
    }

    enum Visibility: Equatable, Sendable {
        case automatic
        case visible
        case redacted
        case sensitive
    }

    let visibility: Visibility
    let mask: Mask

    /// Shows integer, floating-point and Boolean values and redacts everything else.
    public static let auto = OSLogPrivacy(visibility: .automatic, mask: .none)
    /// Shows the value.
    public static let `public` = OSLogPrivacy(visibility: .visible, mask: .none)
    /// Redacts the value, except in debuggable builds.
    public static let `private` = OSLogPrivacy(visibility: .redacted, mask: .none)
    /// Redacts the value, even in debuggable builds.
    public static let sensitive = OSLogPrivacy(visibility: .sensitive, mask: .none)

    public static func auto(mask: Mask) -> OSLogPrivacy {
        OSLogPrivacy(visibility: .automatic, mask: mask)
    }

    public static func `private`(mask: Mask) -> OSLogPrivacy {
        OSLogPrivacy(visibility: .redacted, mask: mask)
    }

    public static func sensitive(mask: Mask) -> OSLogPrivacy {
        OSLogPrivacy(visibility: .sensitive, mask: mask)
    }

    func display(isScalar: Bool) -> OSLogInterpolation.Display {
        switch visibility {
        case .automatic: return isScalar ? .shown : .revealable
        case .visible: return .shown
        case .redacted: return .revealable
        case .sensitive: return .hidden
        }
    }
}

/// A log message written as a string literal, whose interpolated values are redacted according to
/// their privacy.
public struct AndroidLogMessage: ExpressibleByStringInterpolation {
    let segments: [OSLogInterpolation.Segment]

    public init(stringLiteral value: String) {
        segments = [.literal(value)]
    }

    public init(stringInterpolation: OSLogInterpolation) {
        segments = stringInterpolation.segments
    }

    /// The message with redacted values replaced. `revealingPrivateValues` shows every value that
    /// is not `.sensitive`, as Xcode's console does on Darwin.
    func text(revealingPrivateValues: Bool) -> String {
        var text = ""
        for segment in segments {
            switch segment {
            case .literal(let literal):
                text.append(literal)
            case .value(let format, let display, let mask):
                if display == .shown || (display == .revealable && revealingPrivateValues) {
                    text.append(format())
                } else if mask.isHash {
                    text.append("<mask.hash: '\(maskHash(format()))'>")
                } else {
                    text.append("<private>")
                }
            }
        }
        return text
    }
}

/// Values are evaluated where the message is written, like any argument, and formatted only when
/// the log shows them or hashes them.
public struct OSLogInterpolation: StringInterpolationProtocol {
    enum Display {
        case shown
        /// Shown only when private values are revealed.
        case revealable
        case hidden
    }

    enum Segment {
        case literal(String)
        case value(format: () -> String, display: Display, mask: OSLogPrivacy.Mask)
    }

    var segments: [Segment]

    public init(literalCapacity: Int, interpolationCount: Int) {
        segments = []
        segments.reserveCapacity(interpolationCount * 2 + 1)
    }

    public mutating func appendLiteral(_ literal: String) {
        segments.append(.literal(literal))
    }

    public mutating func appendInterpolation<Value>(_ value: Value, privacy: OSLogPrivacy = .auto) {
        append({ String(describing: value) }, privacy: privacy, isScalar: false)
    }

    public mutating func appendInterpolation<Value: BinaryInteger>(_ value: Value, privacy: OSLogPrivacy = .auto) {
        append({ String(describing: value) }, privacy: privacy, isScalar: true)
    }

    /// Formats the value like Darwin's default, C's `%f`.
    public mutating func appendInterpolation<Value: BinaryFloatingPoint>(
        _ value: Value,
        privacy: OSLogPrivacy = .auto
    ) {
        append({ formatFixed(Double(value)) }, privacy: privacy, isScalar: true)
    }

    public mutating func appendInterpolation(_ value: Bool, privacy: OSLogPrivacy = .auto) {
        append({ String(describing: value) }, privacy: privacy, isScalar: true)
    }

    private mutating func append(_ format: @escaping () -> String, privacy: OSLogPrivacy, isScalar: Bool) {
        segments.append(.value(format: format, display: privacy.display(isScalar: isScalar), mask: privacy.mask))
    }
}

func formatFixed(_ value: Double) -> String {
    // The longest `%f` output for a Double is -DBL_MAX: 309 integer digits, a sign, a point and 6
    // decimals.
    let text = withUnsafeTemporaryAllocation(of: CChar.self, capacity: 320) { buffer in
        _ = withVaList([value]) { vsnprintf(buffer.baseAddress, buffer.count, "%f", $0) }
        return String(cString: buffer.baseAddress!)
    }
    guard value.isFinite else { return text }
    // glibc and the Windows CRT write LC_NUMERIC's decimal point, which Darwin's log output never
    // does, between the integer digits and the 6 fraction digits.
    var integer = text.dropLast(6)
    while let last = integer.last, !("0"..."9").contains(last) {
        integer.removeLast()
    }
    return integer + "." + text.suffix(6)
}

/// Mixed into every hash so masks cannot be recomputed in another process, even when
/// `SWIFT_DETERMINISTIC_HASHING` disables `Hasher`'s random seed.
private let maskSalt = (UInt64.random(in: .min ... .max), UInt64.random(in: .min ... .max))

/// A hex-encoded 128-bit hash of the text, keyed with a per-process random salt like Darwin's.
func maskHash(_ text: String) -> String {
    var hash = ""
    var round = 0
    // `Hasher` produces 64 bits on 64-bit platforms and 32 bits on 32-bit ones.
    while hash.utf8.count < 32 {
        var hasher = Hasher()
        hasher.combine(maskSalt.0)
        hasher.combine(maskSalt.1)
        hasher.combine(round)
        hasher.combine(text)
        let digits = String(UInt(bitPattern: hasher.finalize()), radix: 16)
        hash += String(repeating: "0", count: UInt.bitWidth / 4 - digits.utf8.count) + digits
        round += 1
    }
    return hash
}
#endif
