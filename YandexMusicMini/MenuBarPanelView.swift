//
//  MenuBarPanelView.swift
//  YandexMusicMini
//
//  Compact menu bar panel in the style of macOS Control Center "Now Playing".
//  Shows Yandex Music only; other players show the empty state.
//
//  Progress: TrackData.elapsedSeconds is the position at the moment
//  TrackData.timestampEpochSec. Live position = elapsed + (now - timestamp) * rate.
//

import SwiftUI

struct MenuBarPanelView: View {
    @StateObject private var vm = YMTrackViewModel()
    @ObservedObject private var likes = YMLikeService.shared
    private let bridge = YMMediaRemoteBridge.shared

    /// Position set by the user's seek, until the player reports a newer one.
    @State private var seekOverride: (value: Double, at: Date)?
    @State private var showSettings = false

    private let corner: CGFloat = 18

    private var trackKey: String { "\(vm.track?.artist ?? "")|\(vm.track?.title ?? "")" }
    private var showPlayer: Bool { vm.isYandex && vm.track != nil }
    private var isPlaying: Bool { vm.track?.isPlaying == true }
    private var artwork: NSImage? { vm.track?.artworkData.flatMap { NSImage(data: $0) } }

    /// Known position and the moment it was valid.
    private var basePosition: (value: Double, at: Date) {
        let reported = (value: vm.track?.elapsedSeconds ?? 0,
                        at: Date(timeIntervalSince1970: vm.track?.timestampEpochSec ?? 0))
        if let o = seekOverride, o.at > reported.at { return o }
        return reported
    }

    var body: some View {
        Group {
            if showSettings {
                SettingsView(likes: likes) { showSettings = false }
            } else if showPlayer {
                player
            } else {
                emptyState
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .frame(width: 290)
        .background { backdrop }
//        .panelGlass(cornerRadius: corner)
//        .padding(6)
        .animation(.smooth(duration: 0.25), value: showPlayer)
        .animation(.smooth(duration: 0.25), value: showSettings)
        .task(id: trackKey) {
            seekOverride = nil
            await likes.trackChanged(title: vm.track?.title, artist: vm.track?.artist)
        }
    }

    // MARK: - Player

    private var player: some View {
        VStack(spacing: 6) {
            HStack(spacing: 10) {
                ArtworkView(image: artwork)

                VStack(alignment: .leading, spacing: 1) {
                    Text(vm.track?.title ?? "—")
                        .font(.system(size: 13, weight: .semibold))
                        .lineLimit(1)
                    Text(vm.track?.artist ?? "")
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }

                Spacer(minLength: 4)

                likeButton
            }

            if let duration = vm.track?.durationSeconds, duration > 0 {
                let base = basePosition
                SeekBar(baseElapsed: base.value,
                        baseDate: base.at,
                        duration: duration,
                        isPlaying: isPlaying,
                        rate: max(vm.track?.playbackRate ?? 1, 0.0001)) { target in
                    bridge.seek(to: target)
                    seekOverride = (target, Date())   // optimistic jump
                }
            }

            controls
        }
    }

    private var likeButton: some View {
        Button {
            if likes.hasToken {
                Task { await likes.toggleLike() }
            } else {
                showSettings = true
            }
        } label: {
            Image(systemName: likes.isLiked ? "heart.fill" : "heart")
                .font(.system(size: 14, weight: .medium))
                .foregroundStyle(likes.isLiked ? AnyShapeStyle(Color.pink) : AnyShapeStyle(.secondary))
                .contentTransition(.symbolEffect(.replace))
                .symbolEffect(.bounce, value: likes.isLiked)
        }
        .buttonStyle(HoverCircleStyle(size: 28))
        .disabled(likes.isBusy)
        .help(!likes.hasToken
              ? "Подключите аккаунт Яндекса, чтобы добавлять в избранное"
              : (likes.lastError ?? (likes.isLiked ? "Убрать из избранного" : "Добавить в избранное")))
        .accessibilityLabel(likes.isLiked ? "Убрать из избранного" : "Добавить в избранное")
    }

    private var settingsButton: some View {
        Button { showSettings = true } label: {
            Image(systemName: "gearshape")
                .font(.system(size: 12))
                .foregroundStyle(.secondary)
        }
        .buttonStyle(HoverCircleStyle(size: 24))
        .help("Настройки")
        .accessibilityLabel("Настройки")
    }

    private var controls: some View {
        ZStack {
            playbackButtons
            HStack {
                Spacer()
                settingsButton
            }
        }
    }

    private var playbackButtons: some View {
        HStack(spacing: 16) {
            Button { bridge.prevTrack() } label: {
                Image(systemName: "backward.fill").font(.system(size: 14))
            }
            .buttonStyle(HoverCircleStyle(size: 30))
            .accessibilityLabel("Предыдущий трек")

            Button { bridge.playPause() } label: {
                Image(systemName: isPlaying ? "pause.fill" : "play.fill")
                    .font(.system(size: 19))
                    .contentTransition(.symbolEffect(.replace))
            }
            .buttonStyle(HoverCircleStyle(size: 34))
            .accessibilityLabel(isPlaying ? "Пауза" : "Воспроизвести")

            Button { bridge.nextTrack() } label: {
                Image(systemName: "forward.fill").font(.system(size: 14))
            }
            .buttonStyle(HoverCircleStyle(size: 30))
            .accessibilityLabel("Следующий трек")
        }
        .foregroundStyle(.primary)
        .frame(maxWidth: .infinity)
    }

    // MARK: - Empty state

    private var emptyState: some View {
        HStack(spacing: 10) {
            ArtworkView(image: nil)
            VStack(alignment: .leading, spacing: 1) {
                Text("Не исполняется")
                    .font(.system(size: 13, weight: .semibold))
                Text("Включите трек в Яндекс Музыке")
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
            settingsButton
        }
    }

    // MARK: - Backdrop (soft tint from artwork, like Apple Music)

    @ViewBuilder
    private var backdrop: some View {
        if showPlayer, let artwork {
            Image(nsImage: artwork)
                .resizable()
                .scaledToFill()
                .blur(radius: 50)
                .saturation(1.3)
                .opacity(0.35)
                .clipShape(RoundedRectangle(cornerRadius: corner, style: .continuous))
                .transition(.opacity)
        }
    }
}

// MARK: - Settings (Yandex account token + quit)

private struct SettingsView: View {
    @ObservedObject var likes: YMLikeService
    let onClose: () -> Void

    @State private var input = ""
    @State private var status: String?
    @State private var saving = false

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("Настройки")
                    .font(.system(size: 13, weight: .semibold))
                Spacer()
                Button(action: onClose) {
                    Image(systemName: "xmark")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(HoverCircleStyle(size: 22))
                .accessibilityLabel("Закрыть настройки")
            }

            if likes.hasToken {
                Label("Аккаунт Яндекса подключён", systemImage: "checkmark.circle.fill")
                    .font(.system(size: 12))
                    .foregroundStyle(.green)

                Button("Отключить аккаунт", role: .destructive) { likes.removeToken() }
                    .controlSize(.small)
            } else {
                Text("Для «Избранного» подключите аккаунт: откройте страницу входа, войдите и скопируйте адрес страницы, куда вас перенаправит, целиком.")
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)

                Button("Открыть вход Яндекса") { NSWorkspace.shared.open(YMTokenStore.authURL) }
                    .controlSize(.small)

                SecureField("Вставьте адрес или токен", text: $input)
                    .textFieldStyle(.roundedBorder)
                    .controlSize(.small)
                    .onSubmit { save() }

                HStack(spacing: 6) {
                    if let status {
                        Text(status)
                            .font(.system(size: 11))
                            .foregroundStyle(.red)
                            .lineLimit(2)
                    }
                    Spacer(minLength: 0)
                    if saving { ProgressView().controlSize(.small) }
                    Button("Сохранить") { save() }
                        .controlSize(.small)
                        .keyboardShortcut(.defaultAction)
                        .disabled(input.isEmpty || saving)
                }
            }

            Divider().padding(.vertical, 2)

            Button("Выйти из YandexMusicMini") { NSApp.terminate(nil) }
                .buttonStyle(.plain)
                .font(.system(size: 12))
                .foregroundStyle(.secondary)
        }
    }

    private func save() {
        guard !input.isEmpty, !saving else { return }
        saving = true
        status = nil
        Task {
            let error = await likes.setToken(input)
            saving = false
            if let error {
                status = error
            } else {
                input = ""
                onClose()
            }
        }
    }
}

// MARK: - Artwork

private struct ArtworkView: View {
    let image: NSImage?

    var body: some View {
        ZStack {
            if let image {
                Image(nsImage: image)
                    .resizable()
                    .scaledToFill()
            } else {
                Rectangle().fill(.quaternary)
                Image(systemName: "music.note")
                    .font(.system(size: 17, weight: .medium))
                    .foregroundStyle(.secondary)
            }
        }
        .frame(width: 42, height: 42)
        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .strokeBorder(Color.primary.opacity(0.08), lineWidth: 0.5)
        )
        .shadow(color: .black.opacity(image == nil ? 0 : 0.25), radius: 4, y: 2)
    }
}

// MARK: - Seek bar (times inline, bar grows on hover)

private struct SeekBar: View {
    let baseElapsed: Double
    let baseDate: Date
    let duration: Double
    let isPlaying: Bool
    let rate: Double
    let onSeek: (Double) -> Void

    @State private var dragValue: Double?
    @State private var hovering = false

    private func live(at now: Date) -> Double {
        let t = isPlaying ? baseElapsed + max(0, now.timeIntervalSince(baseDate)) * rate : baseElapsed
        return min(max(t, 0), duration)
    }

    var body: some View {
        TimelineView(.periodic(from: .now, by: 0.5)) { ctx in
            let shown = dragValue ?? live(at: ctx.date)
            let active = hovering || dragValue != nil

            HStack(spacing: 8) {
                Text(fmtTime(shown))
                    .frame(width: 30, alignment: .trailing)

                GeometryReader { geo in
                    let w = max(geo.size.width, 1)
                    let frac = CGFloat(min(max(shown / duration, 0), 1))
                    let h: CGFloat = active ? 6 : 4

                    ZStack(alignment: .leading) {
                        Capsule().fill(Color.primary.opacity(0.15))
                        Capsule().fill(Color.primary.opacity(active ? 0.9 : 0.7))
                            .frame(width: max(w * frac, h))
                    }
                    .frame(height: h)
                    .frame(maxHeight: .infinity)
                    .contentShape(Rectangle())
                    .onHover { hovering = $0 }
                    .gesture(
                        DragGesture(minimumDistance: 0)
                            .onChanged { v in
                                dragValue = Double(min(max(v.location.x / w, 0), 1)) * duration
                            }
                            .onEnded { v in
                                let target = Double(min(max(v.location.x / w, 0), 1)) * duration
                                dragValue = nil
                                onSeek(target)
                            }
                    )
                    .animation(.easeOut(duration: 0.15), value: active)
                }
                .frame(height: 12)

                Text("−" + fmtTime(duration - shown))
                    .frame(width: 34, alignment: .leading)
            }
            .font(.system(size: 10, weight: .medium).monospacedDigit())
            .foregroundStyle(.secondary)
        }
    }
}

// MARK: - Button style: round hover highlight, like system controls

private struct HoverCircleStyle: ButtonStyle {
    var size: CGFloat

    func makeBody(configuration: Configuration) -> some View {
        HoverBody(configuration: configuration, size: size)
    }

    private struct HoverBody: View {
        let configuration: ButtonStyleConfiguration
        let size: CGFloat
        @State private var hovering = false
        @Environment(\.isEnabled) private var isEnabled

        var body: some View {
            configuration.label
                .frame(width: size, height: size)
                .background(
                    Circle().fill(Color.primary.opacity(
                        configuration.isPressed ? 0.16 : (hovering ? 0.08 : 0)
                    ))
                )
                .contentShape(Circle())
                .scaleEffect(configuration.isPressed ? 0.9 : 1)
                .opacity(isEnabled ? 1 : 0.5)
                .animation(.easeOut(duration: 0.15), value: hovering)
                .animation(.easeOut(duration: 0.1), value: configuration.isPressed)
                .onHover { hovering = $0 }
        }
    }
}

// MARK: - Glass background (Liquid Glass on macOS 26, material on older)

private extension View {
    @ViewBuilder
    func panelGlass(cornerRadius: CGFloat) -> some View {
        if #available(macOS 26.0, *) {
            self.glassEffect(.regular, in: .rect(cornerRadius: cornerRadius))
        } else {
            self.background(.regularMaterial,
                            in: RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
        }
    }
}

private func fmtTime(_ seconds: TimeInterval) -> String {
    let s = Int(max(seconds, 0))
    return String(format: "%d:%02d", s / 60, s % 60)
}

// MARK: - Preview
#Preview {
    MenuBarPanelView()
}
