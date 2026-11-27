//
//  YMTrackViewModel.swift
//  YandexMusicMini
//
//  Thin wrapper around YMMediaRemoteBridge for SwiftUI consumption.
//

import Foundation
import SwiftUI
import Combine

class YMTrackViewModel: ObservableObject {
    @Published var track:    TrackData?
    @Published var hasAny:   Bool = false
    @Published var isYandex: Bool = false

    private let bridge = YMMediaRemoteBridge.shared
    private var cancellables = Set<AnyCancellable>()

    init() {
        bridge.$track
            .receive(on: DispatchQueue.main)
            .sink { [weak self] in self?.track = $0 }
            .store(in: &cancellables)
        bridge.$hasAny
            .receive(on: DispatchQueue.main)
            .sink { [weak self] in self?.hasAny = $0 }
            .store(in: &cancellables)
        bridge.$isYandex
            .receive(on: DispatchQueue.main)
            .sink { [weak self] in self?.isYandex = $0 }
            .store(in: &cancellables)

        bridge.start()
    }

    deinit {
        cancellables.removeAll()
        bridge.stop()
    }
}
