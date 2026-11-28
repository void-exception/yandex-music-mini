//
//  MenuBarLabel.swift
//  YandexMusicMini
//
//  Menu bar item: [artwork] Track title ▶︎/❚❚
//  + launch-at-login helper.
//

import SwiftUI
import AppKit
import ServiceManagement

struct MenuBarLabel: View {
    @ObservedObject private var bridge = YMMediaRemoteBridge.shared

    /// Max title length in the menu bar (longer titles get "…").
    private let maxTitle = 22

    var body: some View {
        if bridge.isYandex, let track = bridge.track, let title = track.title, !title.isEmpty {
            // Icon shows the action, like a player button: ⏸ while playing, ⏵ when paused.
            // Standard Unicode media symbols; \u{FE0E} forces the thin text style
            // instead of the colored emoji.
            let symbol = track.isPlaying == true ? "\u{23F8}\u{FE0E}" : "\u{23F5}\u{FE0E}"

            HStack(spacing: 5) {
                if let art = MenuBarArtwork.image(from: track.artworkData) {
                    Image(nsImage: art)
                }
                Text("\(shorten(title))   \(symbol)")
            }
        } else {
            Image(systemName: "music.note")
        }
    }

    private func shorten(_ s: String) -> String {
        s.count > maxTitle ? String(s.prefix(maxTitle - 1)) + "…" : s
    }
}

// MARK: - Small rounded artwork for the menu bar (cached)

@MainActor
enum MenuBarArtwork {
    private static var lastData: Data?
    private static var lastImage: NSImage?

    static func image(from data: Data?) -> NSImage? {
        guard let data else { return nil }
        if data == lastData { return lastImage }
        guard let source = NSImage(data: data) else { return nil }

        // 18pt artwork + 6pt transparent gap on the right
        // (the menu bar ignores HStack spacing, so the gap is part of the image).
        let side: CGFloat = 18
        let gap: CGFloat = 6
        let size = NSSize(width: side + gap, height: side)
        let image = NSImage(size: size, flipped: false) { _ in
            let artRect = NSRect(x: 0, y: 0, width: side, height: side)
            NSBezierPath(roundedRect: artRect, xRadius: 4, yRadius: 4).addClip()
            source.draw(in: artRect, from: .zero, operation: .sourceOver, fraction: 1)
            return true
        }
        image.isTemplate = false      // keep real colors

        lastData = data
        lastImage = image
        return image
    }
}

// MARK: - Launch at login

enum LoginItem {
    static func enable() {
        let service = SMAppService.mainApp
        guard service.status != .enabled else { return }
        do {
            try service.register()
            print("[YM] added to login items")
        } catch {
            print("[YM] login item error: \(error)")
        }
    }
}
