//
//  UserProfileService.swift
//  RentalTracker
//
//  Maintains deduplicated user profiles in Keychain and synchronizes
//  Firebase UID & profile metadata with the application backend database.
//

import Foundation
import Darwin

final class UserProfileService {
    private struct SyncPayload: Encodable {
        let firebaseUid: String
        let fullName: String
        let email: String
        let authProvider: String
        let profileImageUrl: String?
        let createdAt: Int
    }

    private struct SyncResponse: Decodable {
        let id: Int
        let firebaseUid: String
        let fullName: String
        let email: String
        let authProvider: String
        let profileImageUrl: String?
        let createdAt: Int
        let updatedAt: Int
    }

    private let keychain: KeychainStore
    private let baseURL: URL?
    private let session: URLSession

    init(
        keychain: KeychainStore = KeychainStore(),
        baseURL: URL? = AuthenticationService.defaultBaseURL(),
        session: URLSession = UserProfileService.makeSession()
    ) {
        self.keychain = keychain
        self.baseURL = baseURL
        self.session = session
    }

    private static func makeSession() -> URLSession {
        let config = URLSessionConfiguration.default
        config.timeoutIntervalForRequest = 8
        config.timeoutIntervalForResource = 12
        return URLSession(configuration: config)
    }

    /// Upserts the user profile locally (keyed by Firebase UID to prevent duplicates)
    /// and syncs with the backend user database when reachable.
    func upsertAndSyncProfile(
        firebaseUID: String,
        fullName: String?,
        email: String?,
        authProvider: AuthProviderType,
        profileImageURL: String?,
        creationDate: Date?,
        firebaseIDToken: String? = nil
    ) async -> UserProfile {
        let existing = keychain.loadProfile(for: firebaseUID)
        let now = Date()

        let cleanedIncomingName = fullName?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let cachedAppleName = keychain.loadAppleFullName(key: firebaseUID) ?? ""
        let resolvedName: String = {
            if !cleanedIncomingName.isEmpty { return cleanedIncomingName }
            if let existing, !existing.fullName.isEmpty { return existing.fullName }
            if !cachedAppleName.isEmpty { return cachedAppleName }
            return ""
        }()

        if authProvider == .apple && !resolvedName.isEmpty {
            keychain.saveAppleFullName(resolvedName, key: firebaseUID)
        }

        let cleanedEmail = email?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() ?? ""
        let resolvedEmail = !cleanedEmail.isEmpty ? cleanedEmail : (existing?.email ?? "")
        let resolvedImage = (profileImageURL?.isEmpty == false) ? profileImageURL : existing?.profileImageURL
        let resolvedCreatedAt = existing?.createdAt ?? creationDate ?? now

        var merged = UserProfile(
            firebaseUID: firebaseUID,
            fullName: resolvedName,
            email: resolvedEmail,
            authProvider: authProvider,
            profileImageURL: resolvedImage,
            createdAt: resolvedCreatedAt,
            updatedAt: now
        )

        keychain.saveProfile(merged)

        if let remote = await syncWithBackend(profile: merged, idToken: firebaseIDToken) {
            merged = remote
            keychain.saveProfile(merged)
        }

        return merged
    }

    func cachedProfile(for firebaseUID: String) -> UserProfile? {
        keychain.loadProfile(for: firebaseUID)
    }

    private func syncWithBackend(profile: UserProfile, idToken: String?) async -> UserProfile? {
        guard let baseURL else { return nil }
        guard Self.isLocalLoopbackReachable(host: baseURL.host, port: baseURL.port) else {
            return nil
        }
        let url = baseURL.appendingPathComponent("api/users/firebase-sync")

        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        if let idToken, !idToken.isEmpty {
            request.setValue("Bearer \(idToken)", forHTTPHeaderField: "Authorization")
        }

        let payload = SyncPayload(
            firebaseUid: profile.firebaseUID,
            fullName: profile.fullName,
            email: profile.email,
            authProvider: profile.authProvider.rawValue,
            profileImageUrl: profile.profileImageURL,
            createdAt: Int(profile.createdAt.timeIntervalSince1970)
        )

        guard let body = try? JSONEncoder().encode(payload) else { return nil }
        request.httpBody = body

        do {
            let (data, response) = try await session.data(for: request)
            guard let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode) else {
                return nil
            }
            let decoded = try JSONDecoder().decode(SyncResponse.self, from: data)
            return UserProfile(
                firebaseUID: decoded.firebaseUid,
                fullName: decoded.fullName,
                email: decoded.email,
                authProvider: AuthProviderType(rawValue: decoded.authProvider) ?? profile.authProvider,
                profileImageURL: decoded.profileImageUrl,
                createdAt: Date(timeIntervalSince1970: TimeInterval(decoded.createdAt)),
                updatedAt: Date(timeIntervalSince1970: TimeInterval(decoded.updatedAt))
            )
        } catch {
            // Backend database sync is resilient if the local API server is offline.
            return nil
        }
    }

    private static func isLocalLoopbackReachable(host: String?, port: Int?) -> Bool {
        guard let host = host?.lowercased(), host == "127.0.0.1" || host == "localhost" else {
            return true
        }
        let targetPort = UInt16(port ?? 8000)
        let sock = Darwin.socket(AF_INET, SOCK_STREAM, 0)
        guard sock >= 0 else { return false }
        defer { Darwin.close(sock) }

        var addr = sockaddr_in()
        addr.sin_len = UInt8(MemoryLayout<sockaddr_in>.size)
        addr.sin_family = sa_family_t(AF_INET)
        addr.sin_port = targetPort.bigEndian
        inet_pton(AF_INET, "127.0.0.1", &addr.sin_addr)

        let result = withUnsafePointer(to: &addr) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                Darwin.connect(sock, $0, socklen_t(MemoryLayout<sockaddr_in>.size))
            }
        }
        return result == 0
    }
}
