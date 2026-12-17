import SwiftUI
import AVKit

struct AirPlayButton: UIViewRepresentable {
    var tint: UIColor
    func makeUIView(context: Context) -> AVRoutePickerView {
        let view = AVRoutePickerView()
        view.prioritizesVideoDevices = false
        view.accessibilityLabel = "AirPlay"
        view.accessibilityHint = "Выбрать устройство для звука"
        return view
    }
    func updateUIView(_ view: AVRoutePickerView, context: Context) {
        view.tintColor = tint
        view.activeTintColor = UIColor(red: 1, green: 0.44, blue: 0.24, alpha: 1)
    }
}

struct ContentView: View {
    @EnvironmentObject private var radio: RadioPlayer
    @Environment(\.colorScheme) private var scheme
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var showStations = false
    @State private var showSettings = false
    private var palette: RadioPalette { RadioPalette(scheme) }

    var body: some View {
        NavigationStack {
            GeometryReader { geometry in
                ScrollView(showsIndicators: false) {
                    VStack(spacing: 0) {
                        header
                        Spacer(minLength: 16)
                        PlaybackBadge().padding(.bottom, 20)
                        ArtworkDisc(side: artworkSide(in: geometry.size))
                        trackInformation.padding(.top, 24)
                        PlaybackControls().padding(.top, 24)
                        if let failure = radio.playbackState.failure {
                            Text(failure == .audioSession
                                 ? "Не удалось запустить звук на iPhone. Нажмите воспроизведение, чтобы попробовать ещё раз."
                                 : "Не удалось запустить поток станции. Нажмите воспроизведение, чтобы попробовать ещё раз.")
                                .font(.footnote)
                                .foregroundStyle(palette.secondary)
                                .multilineTextAlignment(.center)
                                .padding(.top, 20)
                                .accessibilityIdentifier("playback-error")
                        }
                        Spacer(minLength: 16)
                    }
                    .padding(.horizontal, 28)
                    .padding(.top, 12)
                    .frame(maxWidth: 520)
                    .frame(minHeight: geometry.size.height)
                    .frame(maxWidth: .infinity)
                }
            }
            .background { RadioBackground() }
            .safeAreaInset(edge: .bottom, spacing: 0) {
                allStationsButton
                    .padding(.horizontal, 28)
                    .padding(.top, 10)
                    .padding(.bottom, 16)
                    .frame(maxWidth: 576)
                    .frame(maxWidth: .infinity)
                    .background(palette.backgroundBottom.opacity(0.96))
            }
            .toolbar(.hidden, for: .navigationBar)
            .navigationDestination(isPresented: $showStations) { StationsView() }
            .sheet(isPresented: $showSettings) { RadioSettingsView() }
        }
        .tint(palette.accentText)
        #if DEBUG
        .onAppear {
            let arguments = ProcessInfo.processInfo.arguments
            if arguments.contains("--uitesting") && arguments.contains("--catalog-preview") {
                showStations = true
            }
        }
        #endif
    }

    private func artworkSide(in size: CGSize) -> CGFloat {
        // Reserve room for readable labels and the full control row before sizing artwork.
        let limit: CGFloat = typeSize.isAccessibilitySize ? 196 : min(278, size.height - 442)
        return max(160, min(limit, size.width - 88))
    }

    private var header: some View {
        HStack(spacing: 14) {
            HStack(alignment: .firstTextBaseline, spacing: 5) {
                Text("omFM")
                    .font(.system(.title, design: .default).weight(.bold))
                    .tracking(-1.2)
                    .foregroundStyle(palette.text)
                Text("RADIO")
                    .font(.system(.caption2, design: .default).weight(.semibold))
                    .tracking(0.8)
                    .foregroundStyle(palette.secondary)
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("omFM Radio")
            .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
            Spacer(minLength: 8)
            AirPlayButton(tint: UIColor(palette.text))
                .frame(width: 48, height: 48)
                .softSurface(radius: 24)
            Button {
                RadioFeedback.selection()
                showSettings = true
            } label: {
                Image(systemName: "slider.horizontal.3")
                    .font(.system(size: 19, weight: .medium))
                    .foregroundStyle(palette.text)
                    .frame(width: 48, height: 48)
                    .contentShape(Circle())
            }
            .buttonStyle(SoftButtonStyle())
            .accessibilityLabel("Настройки")
            .accessibilityIdentifier("settings-button")
        }
    }

    private var trackInformation: some View {
        VStack(spacing: 9) {
            Text(radio.trackTitle.isEmpty ? radio.currentStation.title : radio.trackTitle)
                .font(.system(.largeTitle, design: .default).weight(.semibold))
                .tracking(-0.7)
                .foregroundStyle(palette.text)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
                .accessibilityIdentifier("player-title")
            Text(radio.trackArtist.isEmpty ? radio.currentStation.subtitle : radio.trackArtist)
                .font(.subheadline)
                .foregroundStyle(palette.secondary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
            if !radio.trackTitle.isEmpty {
                Text(radio.currentStation.title)
                    .font(.caption.weight(.medium))
                    .foregroundStyle(palette.accentText)
            }
        }
        .frame(maxWidth: .infinity)
    }

    private var allStationsButton: some View {
        Button {
            RadioFeedback.selection()
            showStations = true
        } label: {
            HStack(spacing: 13) {
                Image(systemName: "square.grid.2x2").font(.system(size: 18, weight: .medium))
                Text("Все станции").font(.headline)
                Spacer(minLength: 8)
                Text("\(Station.all.count)")
                    .font(.subheadline.monospacedDigit())
                    .foregroundStyle(palette.secondary)
                Image(systemName: "chevron.right")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(palette.secondary)
            }
            .foregroundStyle(palette.text)
            .padding(.horizontal, 20)
            .padding(.vertical, 20)
            .frame(maxWidth: .infinity, minHeight: 62)
            .contentShape(RoundedRectangle(cornerRadius: 20))
        }
        .buttonStyle(SoftButtonStyle(radius: 20))
        .accessibilityIdentifier("all-stations-button")
        .accessibilityHint("Выбрать одну из \(Station.all.count) радиостанций")
    }
}

struct PlaybackBadge: View {
    @EnvironmentObject private var radio: RadioPlayer
    @Environment(\.colorScheme) private var scheme
    private var label: String {
        switch radio.playbackState {
        case .paused: return "НА ПАУЗЕ"
        case .connecting: return "ПОДКЛЮЧАЕМСЯ"
        case .playing: return "ПРЯМОЙ ЭФИР"
        case .failed(.stream): return "НЕТ СОЕДИНЕНИЯ"
        case .failed(.audioSession): return "СБОЙ ЗВУКА"
        }
    }
    var body: some View {
        let palette = RadioPalette(scheme)
        HStack(spacing: 8) {
            if radio.playbackState == .connecting {
                ProgressView().controlSize(.mini).tint(palette.accentText)
            } else {
                Circle()
                    .fill(radio.playbackState == .playing ? palette.accent : palette.secondary)
                    .frame(width: 6, height: 6)
            }
            Text(label)
                .font(.caption2.weight(.semibold))
                .tracking(1)
                .foregroundStyle(palette.secondary)
        }
        .padding(.horizontal, 15)
        .padding(.vertical, 9)
        .softSurface(radius: 20, inset: true)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("playback-state")
    }
}

struct ArtworkDisc: View {
    @EnvironmentObject private var radio: RadioPlayer
    @Environment(\.colorScheme) private var scheme
    let side: CGFloat
    var body: some View {
        let palette = RadioPalette(scheme)
        Group {
            if let artwork = radio.artwork ?? UIImage(named: radio.currentStation.artworkName) {
                Image(uiImage: artwork).resizable().scaledToFill()
            } else {
                ZStack {
                    palette.surface
                    Image(systemName: "antenna.radiowaves.left.and.right")
                        .font(.system(size: 70, weight: .ultraLight))
                        .foregroundStyle(palette.secondary)
                }
            }
        }
        .frame(width: side - 38, height: side - 38)
        .clipShape(Circle())
        .overlay { Circle().strokeBorder(palette.edge, lineWidth: 1) }
        .padding(6)
        .background {
            Circle().fill(palette.inset
                .shadow(.inner(color: palette.shadow, radius: 6, x: 3, y: 4))
                .shadow(.inner(color: palette.highlight, radius: 4, x: -3, y: -3)))
        }
        .padding(13)
        .softSurface(radius: side / 2)
        .accessibilityHidden(true)
    }
}

struct PlaybackControls: View {
    @EnvironmentObject private var radio: RadioPlayer
    @Environment(\.colorScheme) private var scheme
    var body: some View {
        HStack(spacing: 30) {
            stationButton(symbol: "backward.end.fill", label: "Предыдущая станция", identifier: "previous-station") {
                radio.prevStation()
            }
            Button {
                RadioFeedback.playback()
                radio.togglePlay()
            } label: {
                Image(systemName: radio.isPlaying ? "pause.fill" : "play.fill")
                    .font(.system(size: 27, weight: .semibold))
                    .offset(x: radio.isPlaying ? 0 : 2)
                    .frame(width: 80, height: 80)
                    .contentShape(Circle())
            }
            .buttonStyle(OrangeButtonStyle())
            .accessibilityLabel(radio.isPlaying ? "Пауза" : "Воспроизвести")
            .accessibilityIdentifier("play-pause-button")
            stationButton(symbol: "forward.end.fill", label: "Следующая станция", identifier: "next-station") {
                radio.nextStation()
            }
        }
    }
    private func stationButton(symbol: String, label: String, identifier: String, action: @escaping () -> Void) -> some View {
        Button {
            RadioFeedback.selection()
            action()
        } label: {
            Image(systemName: symbol)
                .font(.system(size: 19, weight: .medium))
                .foregroundStyle(RadioPalette(scheme).text)
                .frame(width: 54, height: 54)
                .contentShape(Circle())
        }
        .buttonStyle(SoftButtonStyle())
        .accessibilityLabel(label)
        .accessibilityIdentifier(identifier)
    }
}

struct StationsView: View {
    @EnvironmentObject private var radio: RadioPlayer
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var scheme
    private var palette: RadioPalette { RadioPalette(scheme) }
    var body: some View {
        VStack(spacing: 0) {
            header
                .padding(.horizontal, 28)
                .padding(.top, 12)
                .padding(.bottom, 20)
            ScrollView {
                LazyVStack(spacing: 6) {
                    ForEach(Station.all) { station in stationRow(station) }
                }
                .padding(.horizontal, 20)
                .padding(.vertical, 8)
                .frame(maxWidth: 576)
                .frame(maxWidth: .infinity)
            }
            .scrollIndicators(.hidden)
        }
        .background { RadioBackground() }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            catalogMiniPlayer
                .padding(.horizontal, 28)
                .padding(.top, 12)
                .padding(.bottom, 16)
                .frame(maxWidth: 576)
                .frame(maxWidth: .infinity)
                .background(palette.backgroundBottom.opacity(0.96))
        }
        .toolbar(.hidden, for: .navigationBar)
    }
    private var header: some View {
        HStack(spacing: 17) {
            Button { dismiss() } label: {
                Image(systemName: "chevron.left")
                    .font(.system(size: 17, weight: .medium))
                    .foregroundStyle(palette.text)
                    .frame(width: 48, height: 48)
            }
            .buttonStyle(SoftButtonStyle())
            .accessibilityLabel("Вернуться к плееру")
            .accessibilityIdentifier("close-stations-button")
            Text("Станции")
                .font(.title.weight(.semibold))
                .tracking(-0.5)
                .foregroundStyle(palette.text)
                .accessibilityAddTraits(.isHeader)
            Spacer(minLength: 0)
            Text("\(Station.all.count)").font(.subheadline.monospacedDigit()).foregroundStyle(palette.secondary)
        }
    }
    private func stationRow(_ station: Station) -> some View {
        let active = station == radio.currentStation
        return Button {
            RadioFeedback.selection()
            radio.switchTo(station)
        } label: {
            HStack(spacing: 14) {
                Image(station.artworkName).resizable().scaledToFill()
                    .frame(width: 46, height: 46)
                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 4) {
                    Text(station.title).font(.headline).foregroundStyle(palette.text)
                    Text(station.subtitle).font(.caption).foregroundStyle(palette.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                if active {
                    Image(systemName: radio.playbackState == .playing ? "waveform" : "checkmark")
                        .font(.system(size: 18, weight: .medium))
                        .foregroundStyle(palette.accentText).frame(width: 24)
                } else {
                    Image(systemName: "chevron.right").font(.system(size: 11, weight: .medium))
                        .foregroundStyle(palette.secondary).frame(width: 24)
                }
            }
            .padding(.horizontal, 13).padding(.vertical, 12)
            .frame(maxWidth: .infinity, minHeight: 72)
            .contentShape(RoundedRectangle(cornerRadius: 18))
            .softSurface(radius: 18, inset: active)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(station.title), \(station.subtitle)")
        .accessibilityValue(active ? "Выбрана" : "")
        .accessibilityAddTraits(active ? .isSelected : [])
        .accessibilityIdentifier("station-\(station.id)")
    }
    private var catalogMiniPlayer: some View {
        HStack(spacing: 12) {
            Button { dismiss() } label: {
                HStack(spacing: 12) {
                    Group {
                        if let image = radio.artwork ?? UIImage(named: radio.currentStation.artworkName) {
                            Image(uiImage: image).resizable().scaledToFill()
                        } else {
                            Image(systemName: "radio").resizable().scaledToFit()
                        }
                    }
                    .frame(width: 44, height: 44)
                    .clipShape(RoundedRectangle(cornerRadius: 11, style: .continuous))
                    .accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 4) {
                        Text(radio.trackTitle.isEmpty ? radio.currentStation.title : radio.trackTitle)
                            .font(.subheadline.weight(.semibold)).foregroundStyle(palette.text).lineLimit(1)
                        Text(radio.currentStation.title).font(.caption).foregroundStyle(palette.secondary).lineLimit(1)
                    }
                    Spacer(minLength: 0)
                }
                .frame(maxWidth: .infinity, minHeight: 48).contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Открыть плеер, \(radio.currentStation.title)")
            .accessibilityIdentifier("mini-player-open")
            Button {
                RadioFeedback.playback()
                radio.togglePlay()
            } label: {
                Image(systemName: radio.isPlaying ? "pause.fill" : "play.fill")
                    .font(.system(size: 17, weight: .semibold))
                    .frame(width: 46, height: 46).contentShape(Circle())
            }
            .buttonStyle(OrangeButtonStyle())
            .accessibilityLabel(radio.isPlaying ? "Пауза" : "Воспроизвести")
            .accessibilityIdentifier("mini-player-play")
        }
        .padding(12)
        .softSurface(radius: 20)
    }
}
