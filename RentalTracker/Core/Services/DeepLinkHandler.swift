//
//  DeepLinkHandler.swift
//  RentalTracker
//
//  Parses incoming Universal Links and custom scheme deep links for password reset.
//

import Foundation

@MainActor
final class DeepLinkHandler: ObservableObject {
    @Published private(set) var activeResetToken: String?

    func handle(_ url: URL) {
        guard let token = Self.extractResetToken(from: url) else { return }
        activeResetToken = token
    }

    func handle(userActivity: NSUserActivity) {
        guard userActivity.activityType == NSUserActivityTypeBrowsingWeb,
              let url = userActivity.webpageURL else {
            return
        }
        handle(url)
    }

    func clearResetToken() {
        activeResetToken = nil
    }

    static func extractResetToken(from url: URL) -> String? {
        guard let components = URLComponents(url: url, resolvingAgainstBaseURL: true) else {
            return nil
        }

        let scheme = components.scheme?.lowercased() ?? ""
        let host = components.host?.lowercased() ?? ""
        let path = components.path.trimmingCharacters(in: CharacterSet(charactersIn: "/")).lowercased()

        let isCustomSchemeReset = scheme == "rentaltracker" && (host == "reset-password" || path == "reset-password")
        let isWebReset = (scheme == "https" || scheme == "http") && path.hasPrefix("reset-password")

        guard isCustomSchemeReset || isWebReset else {
            return nil
        }

        if let queryToken = components.queryItems?.first(where: { $0.name == "token" })?.value?
            .trimmingCharacters(in: .whitespacesAndNewlines),
           !queryToken.isEmpty {
            return queryToken
        }

        // Support path-based fallback: /reset-password/<token>
        let segments = url.pathComponents.filter { $0 != "/" }
        if segments.count >= 2, segments[0].lowercased() == "reset-password" {
            let pathToken = segments[1].trimmingCharacters(in: .whitespacesAndNewlines)
            if !pathToken.isEmpty {
                return pathToken
            }
        }

        return nil
    }
}
