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
/// Controls which interpolated values are written to a log message.
public enum OSLogPrivacy: Sendable {
    /// Shows values whose interpolation type is numeric or Boolean.
    ///
    /// Other types, including optionals and type-erased values, are redacted.
    case auto
    /// Shows the value in the log.
    case `public`
    /// Redacts the value without evaluating the interpolated expression.
    case `private`
}

/// A message with privacy applied to each interpolated value.
public struct AndroidLogMessage: ExpressibleByStringInterpolation, Sendable {
    let text: String

    /// Creates an already formatted message. Use interpolation to mark individual values as private.
    public init(_ text: String) {
        self.text = text
    }

    public init(stringLiteral value: String) {
        self.init(value)
    }

    public init(stringInterpolation: StringInterpolation) {
        text = stringInterpolation.text
    }

    public struct StringInterpolation: StringInterpolationProtocol {
        var text: String

        public init(literalCapacity: Int, interpolationCount: Int) {
            text = ""
            text.reserveCapacity(literalCapacity)
        }

        public mutating func appendLiteral(_ literal: String) {
            text.append(literal)
        }

        public mutating func appendInterpolation<Value>(
            _ value: @autoclosure () -> Value,
            privacy: OSLogPrivacy = .auto
        ) {
            switch privacy {
            case .public:
                text.append(String(describing: value()))
            case .private:
                text.append("<private>")
            case .auto:
                if Value.self is any BinaryInteger.Type || Value.self is any BinaryFloatingPoint.Type || Value.self == Bool.self {
                    text.append(String(describing: value()))
                } else {
                    text.append("<private>")
                }
            }
        }
    }
}
#endif
