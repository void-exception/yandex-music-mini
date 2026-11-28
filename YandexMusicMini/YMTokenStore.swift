//
//  YMTokenStore.swift
//  YandexMusicMini
//
//  Stores the user's Yandex OAuth token in the macOS Keychain.
//  Nothing secret lives in the source code.
//

import Foundation
import Security

enum YMTokenStore {
    private static let service = "YandexMusicMini"
    private static let account = "yandex-oauth-token"

    /// Yandex login page; after login the browser address contains #access_token=...
    static let authURL = URL(string:
        "https://oauth.yandex.ru/authorize?response_type=token&client_id=23cabbbdc6cd418abb4b39c32c41195d")!

    private static var baseQuery: [String: Any] {
        [
            kSecClass as String:       kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
        ]
    }

    static func load() -> String? {
        var query = baseQuery
        query[kSecReturnData as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne

        var out: CFTypeRef?
        guard SecItemCopyMatching(query as CFDictionary, &out) == errSecSuccess,
              let data = out as? Data,
              let token = String(data: data, encoding: .utf8),
              !token.isEmpty else { return nil }
        return token
    }

    @discardableResult
    static func save(_ token: String) -> Bool {
        delete()
        var query = baseQuery
        query[kSecValueData as String] = Data(token.utf8)
        return SecItemAdd(query as CFDictionary, nil) == errSecSuccess
    }

    static func delete() {
        SecItemDelete(baseQuery as CFDictionary)
    }

    /// Accepts either the bare token or the whole redirect URL with #access_token=...
    static func extract(from input: String) -> String {
        let s = input.trimmingCharacters(in: .whitespacesAndNewlines)
        if let r = s.range(of: "access_token=") {
            return String(s[r.upperBound...].prefix { $0 != "&" && $0 != "#" })
        }
        return s
    }
}
