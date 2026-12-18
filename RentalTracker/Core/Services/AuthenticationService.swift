//
//  AuthenticationService.swift
//  RentalTracker
//
//  Async/await URLSession client for backend authentication, session refresh,
//  and password reset flows.
//

import Foundation

struct AuthUserDTO: Codable, Equatable {
    let id: Int
    let email: String
}

struct AuthSessionResponse: Codable, Equatable {
    let accessToken: String
    let refreshToken: String
    let user: AuthUserDTO
}

struct AuthMessageResponse: Codable, Equatable {
    let message: String
}

struct ResetTokenVerifyResponse: Codable, Equatable {
    let valid: Bool
}

enum AuthServiceError: LocalizedError {
    case invalidConfiguration
    case serverError(statusCode: Int, message: String)
    case networkError(String)
    case invalidResponse

    var errorDescription: String? {
        switch self {
        case .invalidConfiguration:
            return "Authentication server URL is not configured properly."
        case .serverError(_, let message):
            return message
        case .networkError(let message):
            return message
        case .invalidResponse:
            return "Received an unexpected response from the server."
        }
    }

    var isUnauthorized: Bool {
        if case .serverError(let statusCode, _) = self {
            return statusCode == 401
        }
        return false
    }
}

protocol AuthenticationServing {
    func register(email: String, password: String) async throws -> AuthSessionResponse
    func login(email: String, password: String) async throws -> AuthSessionResponse
    func refresh(refreshToken: String) async throws -> AuthSessionResponse
    func logout(refreshToken: String?) async
    func requestPasswordReset(email: String) async throws -> String
    func verifyResetToken(_ token: String) async throws
    func resetPassword(token: String, newPassword: String) async throws -> String
}

final class AuthenticationService: AuthenticationServing {
    private struct CredentialsPayload: Encodable {
        let email: String
        let password: String
    }

    private struct RefreshPayload: Encodable {
        let refreshToken: String
    }

    private struct LogoutPayload: Encodable {
        let refreshToken: String?
    }

    private struct ForgotPasswordPayload: Encodable {
        let email: String
    }

    private struct ResetPasswordPayload: Encodable {
        let token: String
        let newPassword: String
    }

    private struct FastAPIErrorResponse: Decodable {
        let detail: String?
        let message: String?
    }

    private let baseURL: URL?
    private let session: URLSession

    init(
        baseURL: URL? = AuthenticationService.defaultBaseURL(),
        session: URLSession = AuthenticationService.makeURLSession()
    ) {
        self.baseURL = baseURL
        self.session = session
    }

    static func defaultBaseURL() -> URL? {
        if let envURL = ProcessInfo.processInfo.environment["API_BASE_URL"],
           let parsed = URL(string: envURL.trimmingCharacters(in: .whitespacesAndNewlines)) {
            return parsed
        }
        if let plistURL = Bundle.main.object(forInfoDictionaryKey: "API_BASE_URL") as? String,
           !plistURL.isEmpty,
           let parsed = URL(string: plistURL) {
            return parsed
        }
        return URL(string: "http://127.0.0.1:8000")
    }

    private static func makeURLSession() -> URLSession {
        let config = URLSessionConfiguration.default
        config.timeoutIntervalForRequest = 15
        config.timeoutIntervalForResource = 30
        config.waitsForConnectivity = false
        return URLSession(configuration: config)
    }

    // MARK: - Auth API

    func register(email: String, password: String) async throws -> AuthSessionResponse {
        try await post(
            path: "/api/auth/register",
            body: CredentialsPayload(email: email, password: password),
            responseType: AuthSessionResponse.self
        )
    }

    func login(email: String, password: String) async throws -> AuthSessionResponse {
        try await post(
            path: "/api/auth/login",
            body: CredentialsPayload(email: email, password: password),
            responseType: AuthSessionResponse.self
        )
    }

    func refresh(refreshToken: String) async throws -> AuthSessionResponse {
        try await post(
            path: "/api/auth/refresh",
            body: RefreshPayload(refreshToken: refreshToken),
            responseType: AuthSessionResponse.self
        )
    }

    func logout(refreshToken: String?) async {
        _ = try? await post(
            path: "/api/auth/logout",
            body: LogoutPayload(refreshToken: refreshToken),
            responseType: AuthMessageResponse.self
        )
    }

    // MARK: - Password Reset API

    func requestPasswordReset(email: String) async throws -> String {
        let response: AuthMessageResponse = try await post(
            path: "/api/auth/forgot-password",
            body: ForgotPasswordPayload(email: email),
            responseType: AuthMessageResponse.self
        )
        return response.message
    }

    func verifyResetToken(_ token: String) async throws {
        guard let baseURL else { throw AuthServiceError.invalidConfiguration }
        var components = URLComponents(url: baseURL.appendingPathComponent("/api/auth/reset-password/verify"), resolvingAgainstBaseURL: false)
        components?.queryItems = [URLQueryItem(name: "token", value: token)]
        guard let url = components?.url else { throw AuthServiceError.invalidConfiguration }

        var request = URLRequest(url: url)
        request.httpMethod = "GET"
        request.setValue("application/json", forHTTPHeaderField: "Accept")

        let _: ResetTokenVerifyResponse = try await execute(request, responseType: ResetTokenVerifyResponse.self)
    }

    func resetPassword(token: String, newPassword: String) async throws -> String {
        let response: AuthMessageResponse = try await post(
            path: "/api/auth/reset-password",
            body: ResetPasswordPayload(token: token, newPassword: newPassword),
            responseType: AuthMessageResponse.self
        )
        return response.message
    }

    // MARK: - Networking

    private func post<Body: Encodable, Response: Decodable>(
        path: String,
        body: Body,
        responseType: Response.Type
    ) async throws -> Response {
        guard let baseURL else { throw AuthServiceError.invalidConfiguration }
        let url = baseURL.appendingPathComponent(path)

        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.httpBody = try JSONEncoder().encode(body)

        return try await execute(request, responseType: responseType)
    }

    private func execute<Response: Decodable>(
        _ request: URLRequest,
        responseType: Response.Type
    ) async throws -> Response {
        let data: Data
        let urlResponse: URLResponse

        do {
            (data, urlResponse) = try await session.data(for: request)
        } catch let urlError as URLError {
            if urlError.code == .cannotConnectToHost || urlError.code == .notConnectedToInternet || urlError.code == .timedOut {
                throw AuthServiceError.networkError("Unable to reach the authentication server. Please verify the backend is running and try again.")
            }
            throw AuthServiceError.networkError(urlError.localizedDescription)
        } catch {
            throw AuthServiceError.networkError(error.localizedDescription)
        }

        guard let httpResponse = urlResponse as? HTTPURLResponse else {
            throw AuthServiceError.invalidResponse
        }

        guard (200...299).contains(httpResponse.statusCode) else {
            if let errorPayload = try? JSONDecoder().decode(FastAPIErrorResponse.self, from: data),
               let message = errorPayload.detail ?? errorPayload.message {
                throw AuthServiceError.serverError(statusCode: httpResponse.statusCode, message: message)
            }
            throw AuthServiceError.serverError(
                statusCode: httpResponse.statusCode,
                message: "Request failed with status code \(httpResponse.statusCode)."
            )
        }

        do {
            return try JSONDecoder().decode(responseType, from: data)
        } catch {
            throw AuthServiceError.invalidResponse
        }
    }
}
