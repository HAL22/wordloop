import Foundation

enum APIError: LocalizedError {
    case invalidURL
    case http(Int, String)
    case decoding(Error)
    case message(String)

    var errorDescription: String? {
        switch self {
        case .invalidURL:
            "Could not reach Lex."
        case .http(let code, let body):
            body.isEmpty ? "Request failed (\(code))." : body
        case .decoding:
            "Lex returned something unexpected."
        case .message(let text):
            text
        }
    }
}

enum APIClient {
    private static let session: URLSession = {
        let config = URLSessionConfiguration.default
        config.timeoutIntervalForRequest = 60
        config.timeoutIntervalForResource = 90
        return URLSession(configuration: config)
    }()

    private static let decoder: JSONDecoder = {
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        return decoder
    }()

    private static let encoder: JSONEncoder = {
        let encoder = JSONEncoder()
        encoder.keyEncodingStrategy = .convertToSnakeCase
        return encoder
    }()

    static func get<T: Decodable>(_ path: String) async throws -> T {
        let data = try await getData(path)
        return try decode(T.self, from: data, method: "GET", path: path)
    }

    static func getData(_ path: String) async throws -> Data {
        try await requestData(path, method: "GET")
    }

    static func decode<T: Decodable>(_ type: T.Type, from data: Data) throws -> T {
        try decode(type, from: data, method: "GET", path: "cache")
    }

    static func post<T: Decodable, Body: Encodable>(
        _ path: String,
        body: Body,
        timeout: TimeInterval? = nil
    ) async throws -> T {
        try await send(path, method: "POST", body: body, timeout: timeout)
    }

    static func post<Body: Encodable>(_ path: String, body: Body) async throws {
        let _: EmptyResponse = try await send(path, method: "POST", body: body)
    }

    private static func send<T: Decodable>(
        _ path: String,
        method: String,
        body: (any Encodable)? = nil,
        timeout: TimeInterval? = nil
    ) async throws -> T {
        let data = try await requestData(path, method: method, body: body, timeout: timeout)
        if T.self == EmptyResponse.self {
            return EmptyResponse() as! T
        }
        return try decode(T.self, from: data, method: method, path: path)
    }

    private static func requestData(
        _ path: String,
        method: String,
        body: (any Encodable)? = nil,
        timeout: TimeInterval? = nil
    ) async throws -> Data {
        guard let url = URL(string: AppConfig.apiBaseURL + normalized(path)) else {
            throw APIError.invalidURL
        }
        var request = URLRequest(url: url)
        request.httpMethod = method
        if let timeout {
            request.timeoutInterval = timeout
        }
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.setValue(try await authorizationHeader(), forHTTPHeaderField: "Authorization")
        if let body {
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
            request.httpBody = try encoder.encode(AnyEncodable(body))
        }

        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse else {
            throw APIError.message("No response from Lex.")
        }
        guard (200..<300).contains(http.statusCode) else {
            throw APIError.http(http.statusCode, extractDetail(from: data))
        }
        return data
    }

    private static func decode<T: Decodable>(
        _ type: T.Type,
        from data: Data,
        method: String,
        path: String
    ) throws -> T {
        do {
            return try decoder.decode(type, from: data)
        } catch {
            let snippet = String(data: data, encoding: .utf8).map { String($0.prefix(1200)) } ?? ""
            print("Lex decode failed \(method) \(path): \(error)\n\(snippet)")
            throw APIError.decoding(error)
        }
    }

    private static func authorizationHeader() async throws -> String {
        if let override = ProcessInfo.processInfo.environment["LEX_DEV_TOKEN"], !override.isEmpty {
            return override.hasPrefix("Bearer ") ? override : "Bearer \(override)"
        }
        if let token = await SessionToken.provider(), !token.isEmpty {
            return "Bearer \(token)"
        }
        throw APIError.message("Sign in to continue.")
    }

    private static func normalized(_ path: String) -> String {
        path.hasPrefix("/") ? path : "/\(path)"
    }

    private static func extractDetail(from data: Data) -> String {
        if let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] {
            if let detail = json["detail"] as? String {
                return detail
            }
            if let detail = json["detail"] as? [[String: Any]] {
                return detail.compactMap { $0["msg"] as? String }.joined(separator: " ")
            }
        }
        return String(data: data, encoding: .utf8) ?? ""
    }

}

private struct EmptyResponse: Decodable {}

private struct AnyEncodable: Encodable {
    private let encodeClosure: (Encoder) throws -> Void

    init(_ value: any Encodable) {
        encodeClosure = { encoder in
            try value.encode(to: encoder)
        }
    }

    func encode(to encoder: Encoder) throws {
        try encodeClosure(encoder)
    }
}
