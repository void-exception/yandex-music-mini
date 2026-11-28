////
////  YandexMusicMiniApp.swift
////  YandexMusicMini
////
////  Created by Святослав Стародубцев on 20.11.2026.
////
//
//import SwiftUI
//
//@main
//struct YandexMusicMiniApp: App {
//    init() {
//        // TEMP-DIAG: exercise the exact panel-open path (bridge.start()) at launch
//        let bridge = YMMediaRemoteBridge.shared
//        bridge.start()
//        print("[YM-DIAG] launch: bridge start() done")
//        let url = FileManager.default.temporaryDirectory.appendingPathComponent("ym_diag.log")
//        try? "diag start \(Date()) file=\(url.path)\n".write(to: url, atomically: true, encoding: .utf8)
//        Timer.scheduledTimer(withTimeInterval: 3, repeats: true) { _ in
//            let snap = bridge.snapshot()
//            let t = bridge.track
//            var lines: [String] = ["[\(Date())] hasAny=\(bridge.hasAny) isYandex=\(bridge.isYandex) track=\(t != nil)"]
//            if let t = t {
//                lines.append("  title=\(t.title ?? "nil") artist=\(t.artist ?? "nil") pid=\(String(describing: t.PID)) bundle=\(t.bundleIdentifier ?? "nil")")
//                lines.append("  isPlaying=\(String(describing: t.isPlaying)) dur=\(String(describing: t.durationSeconds)) elapsed=\(String(describing: t.elapsedSeconds)) artwork=\(t.artworkData?.count ?? 0)")
//            }
//            if let snap = snap {
//                lines.append("  dictKeys: \(snap.keys.compactMap { $0 as? String }.joined(separator: ", "))")
//                if let ti = snap["kMRMediaRemoteNowPlayingInfoTitle"] { lines.append("  dictTitle=\(ti)") }
//                if let art = snap["kMRMediaRemoteNowPlayingInfoArtworkData"] as? Data { lines.append("  dictArtworkBytes=\(art.count)") }
//            }
//            let entry = lines.joined(separator: "\n") + "\n"
//            if let old = try? String(contentsOf: url, encoding: .utf8) {
//                try? (old + entry).write(to: url, atomically: true, encoding: .utf8)
//            } else {
//                try? entry.write(to: url, atomically: true, encoding: .utf8)
//            }
//        }
//    }
//
//    var body: some Scene {
//        MenuBarExtra {
//            MenuBarPanelView()
//        } label: {
//            Image(systemName: "music.note")
//        }
//        .menuBarExtraStyle(.window)
//    }
//}
//
//  YandexMusicMiniApp.swift
//  YandexMusicMini
//

import SwiftUI

@main
struct YandexMusicMiniApp: App {
    init() {
        // Start listening immediately so the menu bar title is live
        // even before the panel is opened.
        YMMediaRemoteBridge.shared.start()
        LoginItem.enable()
    }

    var body: some Scene {
        MenuBarExtra {
            MenuBarPanelView()
        } label: {
            MenuBarLabel()
        }
        .menuBarExtraStyle(.window)
    }
}
