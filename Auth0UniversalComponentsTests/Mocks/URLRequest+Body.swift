import Foundation

extension URLRequest {
    /// The request's body as key-value pairs, read from JSON or a URL-encoded form. `URLProtocol` often gets the body
    /// as a stream instead of `httpBody`, so both are read. Empty when there is none.
    var bodyFields: [String: Any] {
        guard let data = bodyData, !data.isEmpty else { return [:] }
        if let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any] { return object }
        var components = URLComponents()
        components.percentEncodedQuery = String(data: data, encoding: .utf8)
        var fields: [String: Any] = [:]
        for item in components.queryItems ?? [] { fields[item.name] = item.value }
        return fields
    }

    private var bodyData: Data? {
        if let httpBody { return httpBody }
        guard let stream = httpBodyStream else { return nil }
        stream.open()
        defer { stream.close() }
        var bytes = Data()
        var buffer = [UInt8](repeating: 0, count: 4096)
        while stream.hasBytesAvailable {
            let count = stream.read(&buffer, maxLength: buffer.count)
            if count <= 0 { break }
            bytes.append(buffer, count: count)
        }
        return bytes
    }
}
