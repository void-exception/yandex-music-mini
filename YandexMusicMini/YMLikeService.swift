//
//  YMLikeService.swift
//  YandexMusicMini
//
//  "Add to favorites" via the (unofficial) Yandex Music API, because Yandex
//  Music desktop ignores the system "like" command.
//
//  Flow: current track (artist + title) -> search -> trackId:albumId ->
//  POST /users/{uid}/likes/tracks/add-multiple  (or /remove).
//

import Foundation
import Combine

@MainActor
final class YMLikeService: ObservableObject {
    static let shared = YMLikeService()

    /// OAuth token of YOUR Yandex account. Do not publish it anywhere.
    static let oauthToken = "y0__wgBEN2Lz50GGN74BiDS_aaAGjC1m--mCF3aPTHtaM644MEUJZdqo6FA8xeX"

    @Published private(set) var isLiked   = false
    @Published private(set) var isBusy    = false
    @Published private(set) var lastError: String?

    private let base = URL(string: "https://api.music.yandex.net")!
    private var uid: Int?
    private var likedIDs: Set<String>?       // track IDs from your likes
    private var currentKey: String?          // "artist|title"
    private var currentTrackID: String?      // "trackId:albumId"

    private init() {}

    private var hasToken: Bool {
        !Self.oauthToken.isEmpty && Self.oauthToken != "PASTE_TOKEN_HERE"
    }

    // MARK: - Public

    /// Call whenever the playing track changes.
    func trackChanged(title: String?, artist: String?) async {
        guard let title, !title.isEmpty else {
            currentKey = nil; currentTrackID = nil; isLiked = false
            return
        }
        let key = "\(artist ?? "")|\(title)"
        guard key != currentKey else { return }
        currentKey = key
        currentTrackID = nil
        isLiked = false

        guard hasToken else { lastError = "Не задан OAuth-токен"; return }

        do {
            try await ensureAccount()
            let id = try await findTrack(title: title, artist: artist)
            guard currentKey == key else { return }          // track changed meanwhile
            currentTrackID = id
            if let id {
                isLiked = likedIDs?.contains(Self.trackPart(id)) ?? false
                lastError = nil
            } else {
                lastError = "Трек не найден в каталоге"
            }
        } catch {
            lastError = error.localizedDescription
            print("[YM][like] \(error.localizedDescription)")
        }
    }

    func toggleLike() async {
        guard !isBusy else { return }
        guard hasToken else { lastError = "Не задан OAuth-токен"; return }
        guard let uid, let id = currentTrackID else { return }

        let newValue = !isLiked
        isBusy = true
        isLiked = newValue                                   // optimistic
        do {
            let action = newValue ? "add-multiple" : "remove"
            _ = try await request("/users/\(uid)/likes/tracks/\(action)",
                                  method: "POST",
                                  form: ["track-ids": id])
            if newValue { likedIDs?.insert(Self.trackPart(id)) }
            else        { likedIDs?.remove(Self.trackPart(id)) }
            lastError = nil
        } catch {
            isLiked = !newValue                              // rollback
            lastError = error.localizedDescription
            print("[YM][like] \(error.localizedDescription)")
        }
        isBusy = false
    }

    // MARK: - API steps

    private func ensureAccount() async throws {
        if uid == nil {
            let r = try await request("/account/status")
            guard let account = (r as? [String: Any])?["account"] as? [String: Any],
                  let u = (account["uid"] as? NSNumber)?.intValue else {
                throw YMError.badToken
            }
            uid = u
        }
        if likedIDs == nil, let uid {
            let r = try await request("/users/\(uid)/likes/tracks")
            let library = (r as? [String: Any])?["library"] as? [String: Any]
            let tracks  = library?["tracks"] as? [[String: Any]] ?? []
            likedIDs = Set(tracks.compactMap { Self.str($0["id"]) })
        }
    }

    private func findTrack(title: String, artist: String?) async throws -> String? {
        let text = [artist, title].compactMap { $0 }.joined(separator: " ")
        let r = try await request("/search", query: [
            URLQueryItem(name: "text", value: text),
            URLQueryItem(name: "type", value: "track"),
            URLQueryItem(name: "page", value: "0"),
        ])
        let tracks  = (r as? [String: Any])?["tracks"] as? [String: Any]
        let results = tracks?["results"] as? [[String: Any]] ?? []

        let wantTitle  = title.lowercased()
        let wantArtist = (artist ?? "").lowercased()

        func artistsOf(_ t: [String: Any]) -> String {
            ((t["artists"] as? [[String: Any]]) ?? [])
                .compactMap { ($0["name"] as? String)?.lowercased() }
                .joined(separator: ", ")
        }

        let best =
            results.first { ($0["title"] as? String)?.lowercased() == wantTitle
                            && (wantArtist.isEmpty || wantArtist.contains(artistsOf($0)) || artistsOf($0).contains(wantArtist)) }
            ?? results.first { ($0["title"] as? String)?.lowercased() == wantTitle }
            ?? results.first

        guard let best, let trackID = Self.str(best["id"]) else { return nil }
        let albumID = (best["albums"] as? [[String: Any]])?.first.flatMap { Self.str($0["id"]) }
        return albumID.map { "\(trackID):\($0)" } ?? trackID
    }

    // MARK: - HTTP

    private func request(_ path: String,
                         method: String = "GET",
                         query: [URLQueryItem] = [],
                         form: [String: String]? = nil) async throws -> Any {
        var comps = URLComponents(url: base.appendingPathComponent(path), resolvingAgainstBaseURL: false)!
        if !query.isEmpty { comps.queryItems = query }

        var req = URLRequest(url: comps.url!)
        req.httpMethod = method
        req.timeoutInterval = 15
        req.setValue("OAuth \(Self.oauthToken)", forHTTPHeaderField: "Authorization")
        req.setValue("YandexMusicAndroid/24023621", forHTTPHeaderField: "X-Yandex-Music-Client")

        if let form {
            var body = URLComponents()
            body.queryItems = form.map { URLQueryItem(name: $0.key, value: $0.value) }
            req.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
            req.httpBody = body.percentEncodedQuery?.data(using: .utf8)
        }

        let (data, resp) = try await URLSession.shared.data(for: req)
        let code = (resp as? HTTPURLResponse)?.statusCode ?? 0
        if code == 401 || code == 403 { throw YMError.badToken }
        guard (200..<300).contains(code) else {
            throw YMError.http(code, String(data: data, encoding: .utf8) ?? "")
        }
        let json = try JSONSerialization.jsonObject(with: data)
        return (json as? [String: Any])?["result"] ?? json
    }

    // MARK: - Helpers

    private static func str(_ v: Any?) -> String? {
        if let s = v as? String   { return s }
        if let n = v as? NSNumber { return n.stringValue }
        return nil
    }

    private static func trackPart(_ id: String) -> String {
        String(id.split(separator: ":").first ?? "")
    }
}

enum YMError: LocalizedError {
    case badToken
    case http(Int, String)

    var errorDescription: String? {
        switch self {
        case .badToken:           return "Токен недействителен или истёк"
        case .http(let c, let b): return "Ошибка API \(c): \(b.prefix(200))"
        }
    }
}
