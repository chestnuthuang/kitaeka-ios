import Foundation

/// SwiftData traps when decoding nested Codable structs that contain optionals (seen with `METByIntensity`), so
/// models keep such values as JSON `Data` behind a computed property of the real type.
enum StoredJSON {
    static func encode<Value: Encodable>(_ value: Value) -> Data {
        // Encoding plain value types cannot fail.
        (try? encoder.encode(value)) ?? Data()
    }

    static func decode<Value: Decodable>(_ type: Value.Type, from data: Data) -> Value? {
        try? decoder.decode(type, from: data)
    }

    private static let encoder: JSONEncoder = {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        return encoder
    }()

    private static let decoder: JSONDecoder = {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return decoder
    }()
}
