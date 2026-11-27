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
    /// Shows numeric and Boolean values and redacts all other types.
    case auto
    case `public`
    case `private`
}

/// A message with privacy applied to each interpolated value.
public struct OSLogMessage: ExpressibleByStringInterpolation, Sendable {
    let text: String

    public init(stringLiteral value: String) {
        text = value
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
                let value = value()
                let valueType: Any.Type = type(of: value)
                if valueType is any BinaryInteger.Type || valueType is any BinaryFloatingPoint.Type || valueType == Bool.self {
                    text.append(String(describing: value))
                } else {
                    text.append("<private>")
                }
            }
        }
    }
}
#endif
