import Foundation

enum APIError: LocalizedError {
    case invalidURL
    case invalidResponse
    case server(String)
    case decoding(String)

    var errorDescription: String? {
        switch self {
        case .invalidURL:
            return "The backend URL is invalid."
        case .invalidResponse:
            return "The backend returned an unexpected response."
        case .server(let message):
            return message
        case .decoding(let message):
            return message
        }
    }
}

final class APIClient {
    private let session: URLSession
    private let encoder = JSONEncoder()
    private let decoder: JSONDecoder = {
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase

        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]

        decoder.dateDecodingStrategy = .custom { container in
            let value = try container.singleValueContainer().decode(String.self)
            if let date = APIClient.parseISODate(value, primary: formatter) {
                return date
            }
            let context = DecodingError.Context(
                codingPath: container.codingPath,
                debugDescription: "Invalid ISO8601 date"
            )
            throw DecodingError.dataCorrupted(context)
        }

        return decoder
    }()

    init(session: URLSession = .shared) {
        self.session = session
        encoder.keyEncodingStrategy = .convertToSnakeCase
    }

    private static func parseISODate(_ value: String, primary: ISO8601DateFormatter) -> Date? {
        if let date = primary.date(from: value) {
            return date
        }

        let internet = ISO8601DateFormatter()
        internet.formatOptions = [.withInternetDateTime]
        if let date = internet.date(from: value) {
            return date
        }

        let needsTimezone = value.contains("T") && !value.hasSuffix("Z") && !value.contains("+")
        if needsTimezone {
            let utcValue = value + "Z"
            if let date = primary.date(from: utcValue) {
                return date
            }
            if let date = internet.date(from: utcValue) {
                return date
            }
        }

        return nil
    }

    func fetchProfile(baseURL: String) async throws -> Profile {
        try await request(path: "/api/profile", baseURL: baseURL)
    }

    func updateProfile(_ profile: Profile, baseURL: String) async throws -> Profile {
        try await request(path: "/api/profile", method: "PUT", body: profile, baseURL: baseURL)
    }

    func fetchDashboard(day: String?, baseURL: String) async throws -> DashboardResponse {
        var path = "/api/dashboard"
        if let day, !day.isEmpty {
            path += "?day=\(day)"
        }
        return try await request(path: path, baseURL: baseURL)
    }

    func analyzeMeal(
        baseURL: String,
        imageData: Data,
        fileName: String,
        mealType: MealType,
        consumedAt: Date
    ) async throws -> AnalyzeMealDraftResponse {
        guard let base = URL(string: baseURL), let url = URL(string: "/api/meals/analyze", relativeTo: base) else {
            throw APIError.invalidURL
        }

        let boundary = "Boundary-\(UUID().uuidString)"
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("multipart/form-data; boundary=\(boundary)", forHTTPHeaderField: "Content-Type")

        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]

        var body = Data()
        body.appendMultipartField(named: "meal_type", value: mealType.rawValue, boundary: boundary)
        body.appendMultipartField(named: "consumed_at", value: formatter.string(from: consumedAt), boundary: boundary)
        body.appendMultipartFile(
            named: "image",
            fileName: fileName,
            mimeType: "image/jpeg",
            fileData: imageData,
            boundary: boundary
        )
        body.appendString("--\(boundary)--\r\n")
        request.httpBody = body

        let (data, response) = try await session.data(for: request)
        try validate(response: response, data: data)
        return try decode(AnalyzeMealDraftResponse.self, from: data)
    }

    func saveMeal(_ payload: SaveMealRequest, baseURL: String) async throws -> AnalyzeMealResponse {
        try await request(path: "/api/meals", method: "POST", body: payload, baseURL: baseURL)
    }

    private func request<T: Decodable>(path: String, baseURL: String) async throws -> T {
        guard let base = URL(string: baseURL), let url = URL(string: path, relativeTo: base) else {
            throw APIError.invalidURL
        }
        let (data, response) = try await session.data(from: url)
        try validate(response: response, data: data)
        return try decode(T.self, from: data)
    }

    private func request<T: Decodable, Body: Encodable>(
        path: String,
        method: String,
        body: Body,
        baseURL: String
    ) async throws -> T {
        guard let base = URL(string: baseURL), let url = URL(string: path, relativeTo: base) else {
            throw APIError.invalidURL
        }
        var request = URLRequest(url: url)
        request.httpMethod = method
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try encoder.encode(body)
        let (data, response) = try await session.data(for: request)
        try validate(response: response, data: data)
        return try decode(T.self, from: data)
    }

    private func decode<T: Decodable>(_ type: T.Type, from data: Data) throws -> T {
        do {
            return try decoder.decode(T.self, from: data)
        } catch {
            let payload = String(data: data, encoding: .utf8) ?? "<non-utf8 response>"
            print("API decode failure for \(T.self): \(error)")
            print("Response payload: \(payload)")
            throw APIError.decoding("Response decoding failed: \(error.localizedDescription)")
        }
    }

    private func validate(response: URLResponse, data: Data) throws {
        guard let http = response as? HTTPURLResponse else {
            throw APIError.invalidResponse
        }
        guard (200...299).contains(http.statusCode) else {
            if
                let payload = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                let detail = payload["detail"] as? String
            {
                throw APIError.server(detail)
            }
            throw APIError.server("Request failed with status \(http.statusCode).")
        }
    }
}

private extension Data {
    mutating func appendString(_ string: String) {
        append(Data(string.utf8))
    }

    mutating func appendMultipartField(named name: String, value: String, boundary: String) {
        appendString("--\(boundary)\r\n")
        appendString("Content-Disposition: form-data; name=\"\(name)\"\r\n\r\n")
        appendString("\(value)\r\n")
    }

    mutating func appendMultipartFile(named name: String, fileName: String, mimeType: String, fileData: Data, boundary: String) {
        appendString("--\(boundary)\r\n")
        appendString("Content-Disposition: form-data; name=\"\(name)\"; filename=\"\(fileName)\"\r\n")
        appendString("Content-Type: \(mimeType)\r\n\r\n")
        append(fileData)
        appendString("\r\n")
    }
}
