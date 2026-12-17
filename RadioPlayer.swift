import Foundation
import Combine
import AVFoundation
import MediaPlayer
import UIKit

enum PlaybackFailure: Equatable {
    case stream, audioSession
}

enum PlaybackState: Equatable {
    case paused, connecting, playing, failed(PlaybackFailure)

    var failure: PlaybackFailure? {
        if case let .failed(reason) = self { return reason }
        return nil
    }
}

/// Stream metadata only. Station names are a presentation fallback, never a track.
struct TrackMetadata: Equatable {
    let artist: String
    let title: String

    init(artist: String = "", title: String = "") {
        self.artist = artist.trimmingCharacters(in: .whitespacesAndNewlines)
        self.title = title.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    static func parse(_ text: String) -> TrackMetadata {
        let text = text.trimmingCharacters(in: .whitespacesAndNewlines)
        let match = [" — ", " – ", " - "].compactMap { text.range(of: $0) }
            .min { $0.lowerBound < $1.lowerBound }
        guard let range = match else { return TrackMetadata(title: text) }
        return TrackMetadata(artist: String(text[..<range.lowerBound]),
                             title: String(text[range.upperBound...]))
    }

    var displayText: String {
        if artist.isEmpty { return title }
        if title.isEmpty { return artist }
        return "\(artist) — \(title)"
    }

    var artworkQuery: String { [artist, title].filter { !$0.isEmpty }.joined(separator: " ") }
}

/// At most two automatic reconnections after a failed/stalled connection.
struct PlaybackRetryPolicy {
    private(set) var attempts = 0

    mutating func nextDelay() -> TimeInterval? {
        guard attempts < 2 else { return nil }
        attempts += 1
        return TimeInterval(attempts)
    }

    mutating func reset() { attempts = 0 }
}

@MainActor
final class RadioPlayer: NSObject, ObservableObject {
    static let shared = RadioPlayer(
        preparePlayback: !ProcessInfo.processInfo.arguments.contains("--uitesting") &&
            ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] == nil
    )

    /// User intent; stays true while the stream connects or buffers.
    @Published private(set) var isPlaying = false
    @Published private(set) var playbackState: PlaybackState = .paused
    @Published private(set) var currentStation: Station = .all.first!
    @Published private(set) var trackTitle = ""
    @Published private(set) var trackArtist = ""
    @Published private(set) var nowPlaying = ""
    @Published private(set) var artwork: UIImage?

    private let player = AVPlayer()
    private let defaults: UserDefaults
    private let preparePlayback: Bool
    private let lastStationKey = "lastStationID"
    private var timeControlObservation: NSKeyValueObservation?
    private var itemStatusObservation: NSKeyValueObservation?
    private var metadataCollector: AVPlayerItemMetadataCollector?
    private var metadataOutput: AVPlayerItemMetadataOutput?
    private var itemNotificationTokens: [NSObjectProtocol] = []
    private var notificationTokens: [NSObjectProtocol] = []
    private var remoteCommandTargets: [(MPRemoteCommand, Any)] = []

    // Item replacement invalidates metadata, artwork and delayed work from its predecessor.
    private(set) var metadataGeneration = UUID()
    private var metadataRevision = 0
    private var appliedMetadataRevision = 0
    private var metadataTasks: [UUID: Task<Void, Never>] = [:]
    private var artworkTask: Task<Void, Never>?
    private var artworkRequestID = UUID()
    private var lastArtworkQuery: String?
    private var lastArtworkAt: Date?
    private var reconnectTask: Task<Void, Never>?
    private var connectionTimeoutTask: Task<Void, Never>?
    private var retryPolicy = PlaybackRetryPolicy()
    private var isInterrupted = false
    private var resumeAfterInterruption = false

    override convenience init() {
        self.init(preparePlayback: true, defaults: .standard)
    }

    /// Disabling playback keeps tests/previews independent of network and system audio.
    init(preparePlayback: Bool, defaults: UserDefaults = .standard) {
        self.preparePlayback = preparePlayback
        self.defaults = defaults
        super.init()

        if let savedID = defaults.string(forKey: lastStationKey),
           let station = Station.all.first(where: { $0.id == savedID }) {
            currentStation = station
        }
        artwork = placeholderArtwork(for: currentStation)
        refreshNowPlaying()
        guard preparePlayback else { return }

        timeControlObservation = player.observe(\.timeControlStatus, options: [.initial, .new]) {
            [weak self] _, _ in
            Task { @MainActor [weak self] in self?.refreshPlaybackState() }
        }
        replaceItem()
        setupRemoteCommands()
        notificationTokens.append(NotificationCenter.default.addObserver(
            forName: AVAudioSession.interruptionNotification, object: nil, queue: .main
        ) { [weak self] notification in
            let rawType = notification.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt
            let rawOptions = notification.userInfo?[AVAudioSessionInterruptionOptionKey] as? UInt ?? 0
            Task { @MainActor [weak self] in
                guard let rawType, let type = AVAudioSession.InterruptionType(rawValue: rawType) else { return }
                switch type {
                case .began: self?.interruptionBegan()
                case .ended:
                    self?.interruptionEnded(shouldResume: AVAudioSession.InterruptionOptions(rawValue: rawOptions).contains(.shouldResume))
                @unknown default: break
                }
            }
        })
    }

    deinit {
        timeControlObservation?.invalidate()
        itemStatusObservation?.invalidate()
        reconnectTask?.cancel()
        connectionTimeoutTask?.cancel()
        artworkTask?.cancel()
        for task in metadataTasks.values { task.cancel() }
        for token in notificationTokens + itemNotificationTokens {
            NotificationCenter.default.removeObserver(token)
        }
        for (command, target) in remoteCommandTargets { command.removeTarget(target) }
    }

    func togglePlay() { isPlaying ? pause() : play() }

    func play() {
        let needsNewItem = playbackState.failure != nil || player.currentItem?.status == .failed
        isPlaying = true
        retryPolicy.reset()
        cancelRecovery()
        if isInterrupted {
            resumeAfterInterruption = true
            playbackState = .paused
            refreshNowPlaying()
            return
        }
        playbackState = .connecting
        guard preparePlayback else { refreshNowPlaying(); return }
        do {
            let session = AVAudioSession.sharedInstance()
            // Playback already supports AirPlay; only .playAndRecord accepts the explicit option.
            try session.setCategory(.playback, mode: .default, policy: .longFormAudio, options: [])
            try session.setActive(true)
        } catch {
            finishWithFailure(.audioSession)
            return
        }
        if needsNewItem || player.currentItem == nil { replaceItem() }
        player.automaticallyWaitsToMinimizeStalling = true
        player.play()
        armConnectionTimeout()
        refreshNowPlaying()
    }

    func pause() {
        isPlaying = false
        resumeAfterInterruption = false
        cancelRecovery()
        player.pause()
        playbackState = .paused
        refreshNowPlaying()
    }

    func switchTo(_ station: Station) {
        currentStation = station
        defaults.set(station.id, forKey: lastStationKey)
        trackArtist = ""
        trackTitle = ""
        artwork = placeholderArtwork(for: station)
        lastArtworkQuery = nil
        lastArtworkAt = nil
        retryPolicy.reset()
        replaceItem()
        playbackState = isPlaying && !isInterrupted ? .connecting : .paused
        if preparePlayback && isPlaying && !isInterrupted {
            player.play()
            armConnectionTimeout()
        }
        refreshNowPlaying()
    }

    func nextStation() {
        guard let index = Station.all.firstIndex(of: currentStation) else { return }
        switchTo(Station.all[(index + 1) % Station.all.count])
    }

    func prevStation() {
        guard let index = Station.all.firstIndex(of: currentStation) else { return }
        switchTo(Station.all[(index - 1 + Station.all.count) % Station.all.count])
    }

    // MARK: Item lifecycle and playback state

    private func replaceItem() {
        cancelRecovery()
        metadataGeneration = UUID()
        metadataRevision = 0
        appliedMetadataRevision = 0
        for task in metadataTasks.values { task.cancel() }
        metadataTasks.removeAll()
        cancelArtworkSearch()
        itemStatusObservation?.invalidate()
        itemStatusObservation = nil
        for token in itemNotificationTokens { NotificationCenter.default.removeObserver(token) }
        itemNotificationTokens.removeAll()
        if let oldItem = player.currentItem {
            if let collector = metadataCollector { oldItem.remove(collector) }
            if let output = metadataOutput { oldItem.remove(output) }
        }
        metadataCollector = nil
        metadataOutput = nil
        guard preparePlayback else { return }

        let generation = metadataGeneration
        let item = AVPlayerItem(asset: AVURLAsset(url: currentStation.url))
        item.preferredForwardBufferDuration = 3
        let collector = AVPlayerItemMetadataCollector(identifiers: nil, classifyingLabels: nil)
        collector.setDelegate(self, queue: .main)
        item.add(collector)
        metadataCollector = collector
        let output = AVPlayerItemMetadataOutput(identifiers: nil)
        output.setDelegate(self, queue: .main)
        item.add(output)
        metadataOutput = output
        itemStatusObservation = item.observe(\.status, options: [.initial, .new]) {
            [weak self] _, _ in
            Task { @MainActor [weak self] in
                guard let self, self.metadataGeneration == generation else { return }
                self.refreshPlaybackState()
            }
        }
        for name in [Notification.Name.AVPlayerItemPlaybackStalled, .AVPlayerItemFailedToPlayToEndTime] {
            itemNotificationTokens.append(NotificationCenter.default.addObserver(
                forName: name, object: item, queue: .main
            ) { [weak self] _ in
                Task { @MainActor [weak self] in
                    guard let self, self.metadataGeneration == generation else { return }
                    self.scheduleReconnect()
                }
            })
        }
        player.replaceCurrentItem(with: item)
    }

    private func refreshPlaybackState() {
        guard isPlaying else {
            if playbackState.failure == nil { playbackState = .paused }
            refreshNowPlaying()
            return
        }
        guard !isInterrupted else { return }
        if player.currentItem?.status == .failed {
            scheduleReconnect()
            return
        }
        switch player.timeControlStatus {
        case .playing:
            playbackState = .playing
            cancelRecovery()
            retryPolicy.reset()
        case .paused, .waitingToPlayAtSpecifiedRate:
            playbackState = .connecting
            if reconnectTask == nil { armConnectionTimeout() }
        @unknown default:
            playbackState = .connecting
        }
        refreshNowPlaying()
    }

    private func armConnectionTimeout() {
        guard preparePlayback, isPlaying, !isInterrupted, connectionTimeoutTask == nil else { return }
        let generation = metadataGeneration
        connectionTimeoutTask = Task { @MainActor [weak self] in
            do { try await Task.sleep(nanoseconds: 15_000_000_000) } catch { return }
            guard let self, self.metadataGeneration == generation,
                  self.isPlaying, !self.isInterrupted, self.playbackState != .playing else { return }
            self.connectionTimeoutTask = nil
            self.scheduleReconnect()
        }
    }

    private func scheduleReconnect() {
        guard isPlaying, !isInterrupted, reconnectTask == nil else { return }
        connectionTimeoutTask?.cancel()
        connectionTimeoutTask = nil
        guard let delay = retryPolicy.nextDelay() else { finishWithFailure(.stream); return }
        playbackState = .connecting
        player.pause()
        refreshNowPlaying()
        let generation = metadataGeneration
        reconnectTask = Task { @MainActor [weak self] in
            do { try await Task.sleep(nanoseconds: UInt64(delay * 1_000_000_000)) } catch { return }
            guard let self, self.metadataGeneration == generation, self.isPlaying, !self.isInterrupted else { return }
            self.reconnectTask = nil
            self.replaceItem()
            self.player.play()
            self.armConnectionTimeout()
        }
    }

    private func cancelRecovery() {
        reconnectTask?.cancel()
        reconnectTask = nil
        connectionTimeoutTask?.cancel()
        connectionTimeoutTask = nil
    }

    private func finishWithFailure(_ reason: PlaybackFailure) {
        cancelRecovery()
        isPlaying = false // The next tap retries, instead of pausing an already failed stream.
        player.pause()
        playbackState = .failed(reason)
        refreshNowPlaying()
    }

    // Separate from NotificationCenter so interruption intent is testable without audio.
    func interruptionBegan() {
        guard !isInterrupted else { return }
        resumeAfterInterruption = isPlaying
        isInterrupted = true
        cancelRecovery()
        player.pause()
        playbackState = .paused
        refreshNowPlaying()
    }

    func interruptionEnded(shouldResume: Bool) {
        guard isInterrupted else { return }
        let shouldPlay = shouldResume && resumeAfterInterruption && isPlaying
        isInterrupted = false
        resumeAfterInterruption = false
        if shouldPlay { play() } else { pause() }
    }

    private func setupRemoteCommands() {
        let center = MPRemoteCommandCenter.shared()
        center.playCommand.isEnabled = true
        center.pauseCommand.isEnabled = true
        center.togglePlayPauseCommand.isEnabled = true
        let playTarget = center.playCommand.addTarget { [weak self] _ in
            Task { @MainActor [weak self] in self?.play() }
            return .success
        }
        let pauseTarget = center.pauseCommand.addTarget { [weak self] _ in
            Task { @MainActor [weak self] in self?.pause() }
            return .success
        }
        let toggleTarget = center.togglePlayPauseCommand.addTarget { [weak self] _ in
            Task { @MainActor [weak self] in self?.togglePlay() }
            return .success
        }
        remoteCommandTargets = [(center.playCommand, playTarget),
                                (center.pauseCommand, pauseTarget),
                                (center.togglePlayPauseCommand, toggleTarget)]
    }

    // MARK: Metadata and lock screen

    private var trackMetadata: TrackMetadata { TrackMetadata(artist: trackArtist, title: trackTitle) }

    /// Returns false for metadata belonging to an item that has already been replaced.
    @discardableResult
    func updateTrackMetadata(_ metadata: TrackMetadata, for generation: UUID) -> Bool {
        guard generation == metadataGeneration else { return false }
        if metadata != trackMetadata {
            cancelArtworkSearch()
            artwork = placeholderArtwork(for: currentStation)
        }
        trackArtist = metadata.artist
        trackTitle = metadata.title
        refreshNowPlaying()
        return true
    }

    private func refreshNowPlaying() {
        nowPlaying = trackMetadata.displayText.isEmpty ? currentStation.title : trackMetadata.displayText
        guard preparePlayback else { return }
        var info: [String: Any] = [
            MPMediaItemPropertyTitle: trackTitle.isEmpty ? currentStation.title : trackTitle,
            MPMediaItemPropertyAlbumTitle: currentStation.title,
            MPNowPlayingInfoPropertyIsLiveStream: true,
            MPNowPlayingInfoPropertyDefaultPlaybackRate: 1.0,
            MPNowPlayingInfoPropertyPlaybackRate: playbackState == .playing ? 1.0 : 0.0
        ]
        if !trackArtist.isEmpty { info[MPMediaItemPropertyArtist] = trackArtist }
        let elapsed = player.currentTime().seconds
        info[MPNowPlayingInfoPropertyElapsedPlaybackTime] = elapsed.isFinite ? max(0, elapsed) : 0
        if let image = artwork {
            info[MPMediaItemPropertyArtwork] = MPMediaItemArtwork(boundsSize: image.size) { _ in image }
        }
        let center = MPNowPlayingInfoCenter.default()
        center.nowPlayingInfo = info
        center.playbackState = playbackState == .playing ? .playing : .paused
    }

    private func placeholderArtwork(for station: Station) -> UIImage? {
        UIImage(named: station.artworkName)
    }

    private func cancelArtworkSearch() {
        artworkRequestID = UUID()
        artworkTask?.cancel()
        artworkTask = nil
    }

    private func startArtworkSearch() {
        guard preparePlayback else { return }
        let metadata = trackMetadata
        let query = metadata.artworkQuery
        guard !query.isEmpty else { return }
        if lastArtworkQuery == query, let date = lastArtworkAt, Date().timeIntervalSince(date) < 20 { return }
        lastArtworkQuery = query
        lastArtworkAt = Date()
        cancelArtworkSearch()
        let requestID = artworkRequestID
        let generation = metadataGeneration
        artworkTask = Task { @MainActor [weak self] in
            guard let image = await Self.fetchArtwork(query: query), !Task.isCancelled,
                  let self, self.metadataGeneration == generation,
                  self.artworkRequestID == requestID, self.trackMetadata == metadata else { return }
            self.artwork = image
            self.artworkTask = nil
            self.refreshNowPlaying()
        }
    }

    private static func fetchArtwork(query: String) async -> UIImage? {
        var components = URLComponents(string: "https://itunes.apple.com/search")
        components?.queryItems = [URLQueryItem(name: "term", value: query),
                                  URLQueryItem(name: "entity", value: "song"),
                                  URLQueryItem(name: "limit", value: "1")]
        guard let url = components?.url else { return nil }
        do {
            let (data, response) = try await URLSession.shared.data(from: url)
            guard !Task.isCancelled, (response as? HTTPURLResponse)?.statusCode == 200,
                  let json = try JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let results = json["results"] as? [[String: Any]],
                  let artworkURL = results.first?["artworkUrl100"] as? String,
                  let imageURL = URL(string: artworkURL.replacingOccurrences(of: "100x100", with: "600x600")) else { return nil }
            let (imageData, imageResponse) = try await URLSession.shared.data(from: imageURL)
            guard !Task.isCancelled, (imageResponse as? HTTPURLResponse)?.statusCode == 200 else { return nil }
            return UIImage(data: imageData)
        } catch { return nil }
    }

    private func processMetadataItems(_ items: [AVMetadataItem]) {
        guard !items.isEmpty else { return }
        metadataRevision += 1
        let revision = metadataRevision
        let generation = metadataGeneration
        let taskID = UUID()
        metadataTasks[taskID] = Task { @MainActor [weak self] in
            guard let self else { return }
            defer { self.metadataTasks.removeValue(forKey: taskID) }
            var artist: String?
            var title: String?
            var fallback: String?
            var image: UIImage?
            for item in items {
                guard !Task.isCancelled else { return }
                if let identifier = item.identifier,
                   identifier == .id3MetadataAttachedPicture || identifier == .quickTimeMetadataArtwork || identifier == .commonIdentifierArtwork {
                    if let data = try? await item.load(.dataValue), let loadedImage = UIImage(data: data) {
                        image = loadedImage
                    } else if let data = (try? await item.load(.value)) as? Data {
                        image = UIImage(data: data)
                    }
                    continue
                }
                guard let text = try? await item.load(.stringValue),
                      !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { continue }
                if let identifier = item.identifier {
                    switch identifier {
                    case .id3MetadataLeadPerformer, .quickTimeMetadataArtist, .iTunesMetadataArtist, .commonIdentifierArtist:
                        artist = text
                    case .id3MetadataTitleDescription, .iTunesMetadataSongName, .quickTimeMetadataTitle, .commonIdentifierTitle:
                        title = text
                    default:
                        if fallback == nil || !TrackMetadata.parse(text).artist.isEmpty { fallback = text }
                    }
                } else if fallback == nil { fallback = text }
            }
            guard !Task.isCancelled, self.metadataGeneration == generation,
                  revision >= self.appliedMetadataRevision else { return }
            self.appliedMetadataRevision = revision
            if let rawTitle = title {
                let parsed = TrackMetadata.parse(rawTitle)
                title = parsed.title
                if artist == nil, !parsed.artist.isEmpty { artist = parsed.artist }
            } else if artist == nil, let fallback {
                let parsed = TrackMetadata.parse(fallback)
                artist = parsed.artist
                title = parsed.title
            }
            if artist != nil || title != nil {
                let metadata = TrackMetadata(artist: artist ?? (title == nil ? self.trackArtist : ""),
                                             title: title ?? self.trackTitle)
                self.updateTrackMetadata(metadata, for: generation)
            }
            if let image {
                self.cancelArtworkSearch()
                self.artwork = image
                self.refreshNowPlaying()
            } else if artist != nil || title != nil {
                self.startArtworkSearch()
            }
        }
    }
}

// Explicit actor hops protect callbacks even if AVFoundation changes its delivery queue.
extension RadioPlayer: AVPlayerItemMetadataCollectorPushDelegate {
    nonisolated func metadataCollector(_ metadataCollector: AVPlayerItemMetadataCollector,
                                      didCollect metadataGroups: [AVDateRangeMetadataGroup],
                                      indexesOfNewGroups: IndexSet,
                                      indexesOfModifiedGroups: IndexSet) {
        let indexes = indexesOfNewGroups.union(indexesOfModifiedGroups)
        let items = indexes.filter { metadataGroups.indices.contains($0) }.flatMap { metadataGroups[$0].items }
        Task { @MainActor [weak self] in
            guard let self, self.metadataCollector === metadataCollector else { return }
            self.processMetadataItems(items)
        }
    }
}

extension RadioPlayer: AVPlayerItemMetadataOutputPushDelegate {
    nonisolated func metadataOutput(_ output: AVPlayerItemMetadataOutput,
                                   didOutputTimedMetadataGroups groups: [AVTimedMetadataGroup],
                                   from playerItemTrack: AVPlayerItemTrack?) {
        let items = groups.flatMap(\.items)
        Task { @MainActor [weak self] in
            guard let self, self.metadataOutput === output else { return }
            self.processMetadataItems(items)
        }
    }
}
