//
//  YMMediaRemoteBridge.swift
//  YandexMusicMini
//
//  Now-playing bridge built on the MediaRemoteAdapter Swift package
//  (https://github.com/ejbills/mediaremote-adapter). It reaches MediaRemote
//  through Apple-signed /usr/bin/perl, which still works on macOS 15.4+.
//

import Foundation
import AppKit
import Combine
import MediaRemoteAdapter

let kYandexBundleID = "ru.yandex.desktop.music"

// ── Model ─────────────────────────────────────────────────────────────

struct TrackData {
    let title:              String?
    let artist:             String?
    let album:              String?
    let isPlaying:          Bool?
    let durationSeconds:    Double?
    let elapsedSeconds:     Double?
    let timestampEpochSec:  Double?
    let playbackRate:       Double?
    let bundleIdentifier:   String?
    let applicationName:    String?
    let artworkData:        Data?
    let PID:                Int?
}

// ── Bridge (singleton) ───────────────────────────────────────────────

final class YMMediaRemoteBridge: NSObject, ObservableObject {
    static let shared = YMMediaRemoteBridge()

    @Published var track:    TrackData?
    @Published var hasAny:   Bool = false
    @Published var isYandex: Bool = false

    private let controller = MediaController()
    private var listening = false
    private var lastLoggedBundle: String?

    private override init() {
        super.init()
        controller.onTrackInfoReceived = { [weak self] info in
            DispatchQueue.main.async { self?.apply(info) }
        }
        controller.onListenerTerminated = { [weak self] in
            DispatchQueue.main.async {
                self?.listening = false
                print("[YM] listener terminated")
            }
        }
        controller.onDecodingError = { error, _ in
            print("[YM] decoding error: \(error)")
        }
    }

    // MARK: - Lifecycle

    func start() {
        guard !listening else { return }
        listening = true
        controller.startListening()
        print("[YM] listening started")
    }

    func stop() {
        controller.stopListening()
        listening = false
    }

    // MARK: - Controls (act on the current now-playing app)

    func play()                   { controller.play() }
    func pause()                  { controller.pause() }
    func playPause()              { controller.togglePlayPause() }
    func nextTrack()              { controller.nextTrack() }
    func prevTrack()              { controller.previousTrack() }
    func seek(to seconds: Double) { controller.setTime(seconds: max(0, seconds)) }
    /// May be ignored by Yandex Music (Chromium/Electron players usually don't handle "like").
    func like()                   { controller.likeTrack() }

    // MARK: - Snapshot (kept for compatibility with existing callers)

    func snapshot() -> [String: Any]? {
        guard let t = track else { return nil }
        var d: [String: Any] = [:]
        d["title"] = t.title
        d["artist"] = t.artist
        d["album"] = t.album
        d["isPlaying"] = t.isPlaying
        d["duration"] = t.durationSeconds
        d["elapsed"] = t.elapsedSeconds
        d["bundleIdentifier"] = t.bundleIdentifier
        d["applicationName"] = t.applicationName
        return d
    }

    // MARK: - Apply incoming info

    private func apply(_ info: TrackInfo?) {
        guard let p = info?.payload, let title = p.title, !title.isEmpty else {
            track    = nil
            hasAny   = false
            isYandex = false
            return
        }

        let bundleID = p.bundleIdentifier
        let appName  = p.applicationName

        // Log the player's bundle ID once per change, so it's visible in the console.
        if bundleID != lastLoggedBundle {
            lastLoggedBundle = bundleID
            print("[YM] now playing from: \(bundleID ?? "nil") (\(appName ?? "nil"))")
        }

        let rate    = p.playbackRate ?? ((p.isPlaying ?? false) ? 1 : 0)
        let playing = p.isPlaying ?? (rate > 0)
        let dur     = (p.durationMicros ?? 0) / 1_000_000
        let elap    = p.currentElapsedTime ?? ((p.elapsedTimeMicros ?? 0) / 1_000_000)
        let tsSec   = (p.timestampEpochMicros ?? 0) / 1_000_000

        let data = TrackData(
            title:             title,
            artist:            p.artist,
            album:             p.album,
            isPlaying:         playing,
            durationSeconds:   dur,
            elapsedSeconds:    elap,
            timestampEpochSec: Date().timeIntervalSince1970,
            playbackRate:      rate,
            bundleIdentifier:  bundleID,
            applicationName:   appName,
            artworkData:       p.artwork?.tiffRepresentation,
            PID:               p.PID.map { Int($0) }
        )

        track    = data
        hasAny   = true

        // Match by bundle ID, with a name fallback in case the ID differs.
        let name = (appName ?? "").lowercased()
        isYandex = bundleID == kYandexBundleID
            || (bundleID ?? "").lowercased().contains("yandex")
            || name.contains("yandex") || name.contains("яндекс")
    }
}
