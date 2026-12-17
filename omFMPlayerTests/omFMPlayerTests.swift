import Foundation
import Testing
@testable import omFMPlayer

struct TrackMetadataTests {
    @Test(arguments: ["Artist - Track", "Artist — Track", "Artist – Track", "  Artist — Track\n"])
    func parsesStreamSeparators(_ text: String) {
        #expect(TrackMetadata.parse(text) == TrackMetadata(artist: "Artist", title: "Track"))
    }

    @Test func preservesHyphensInsideNamesAndTitles() {
        #expect(TrackMetadata.parse("A-ha - Take On Me - Live") ==
                TrackMetadata(artist: "A-ha", title: "Take On Me - Live"))
    }

    @Test func acceptsTitleOnlyAndEmptyMetadata() {
        #expect(TrackMetadata.parse("  Instrumental  ") == TrackMetadata(title: "Instrumental"))
        #expect(TrackMetadata.parse(" \n ") == TrackMetadata())
    }

    @Test func recoveryIsBoundedAndCanResetAfterSuccess() {
        var policy = PlaybackRetryPolicy()
        #expect(policy.nextDelay() == 1)
        #expect(policy.nextDelay() == 2)
        #expect(policy.nextDelay() == nil)
        #expect(policy.nextDelay() == nil)
        policy.reset()
        #expect(policy.nextDelay() == 1)
    }
}

@MainActor
struct RadioPlayerTests {
    private func isolatedDefaults() -> UserDefaults {
        let defaults = UserDefaults(suiteName: "omFMPlayerTests.\(UUID().uuidString)")!
        defaults.removeObject(forKey: "lastStationID")
        return defaults
    }

    @Test func cleanLaunchIsPausedWithoutInventedTrack() {
        let radio = RadioPlayer(preparePlayback: false, defaults: isolatedDefaults())
        #expect(radio.currentStation.id == "stream")
        #expect(radio.playbackState == .paused)
        #expect(!radio.isPlaying)
        #expect(radio.trackTitle.isEmpty)
        #expect(radio.trackArtist.isEmpty)
        #expect(radio.nowPlaying == "omFM Main")
    }

    @Test func playbackStateDistinguishesAudioSessionFromStreamFailure() {
        #expect(PlaybackState.failed(.audioSession).failure == .audioSession)
        #expect(PlaybackState.failed(.stream).failure == .stream)
        #expect(PlaybackState.connecting.failure == nil)
    }

    @Test func playIntentAllowsPauseWhileConnecting() {
        let radio = RadioPlayer(preparePlayback: false, defaults: isolatedDefaults())
        radio.play()
        #expect(radio.isPlaying)
        #expect(radio.playbackState == .connecting)
        radio.togglePlay()
        #expect(!radio.isPlaying)
        #expect(radio.playbackState == .paused)
    }

    @Test func pausePreservesTrackMetadata() {
        let radio = RadioPlayer(preparePlayback: false, defaults: isolatedDefaults())
        radio.updateTrackMetadata(TrackMetadata(artist: "Artist", title: "Track"), for: radio.metadataGeneration)
        radio.play()
        radio.pause()
        #expect(radio.trackArtist == "Artist")
        #expect(radio.trackTitle == "Track")
        #expect(radio.nowPlaying == "Artist — Track")
    }

    @Test func switchResetsMetadataAndRejectsPreviousItem() {
        let radio = RadioPlayer(preparePlayback: false, defaults: isolatedDefaults())
        let oldGeneration = radio.metadataGeneration
        radio.updateTrackMetadata(TrackMetadata(artist: "Old artist", title: "Old track"), for: oldGeneration)
        radio.play()
        radio.switchTo(Station.all[1])
        #expect(radio.currentStation.id == "rock")
        #expect(radio.isPlaying)
        #expect(radio.playbackState == .connecting)
        #expect(radio.trackTitle.isEmpty)
        #expect(radio.trackArtist.isEmpty)
        #expect(radio.nowPlaying == "Rock")
        #expect(!radio.updateTrackMetadata(TrackMetadata(title: "Late previous track"), for: oldGeneration))
        #expect(radio.trackTitle.isEmpty)
    }

    @Test func switchingWhilePausedStaysPausedAndRestoresSavedStation() {
        let defaults = isolatedDefaults()
        let radio = RadioPlayer(preparePlayback: false, defaults: defaults)
        radio.switchTo(Station.all[8])
        #expect(!radio.isPlaying)
        #expect(radio.playbackState == .paused)
        #expect(radio.artwork != nil)
        let restored = RadioPlayer(preparePlayback: false, defaults: defaults)
        #expect(restored.currentStation.id == "noir")
        radio.nextStation()
        #expect(radio.currentStation.id == "stream")
        radio.prevStation()
        #expect(radio.currentStation.id == "noir")
    }

    @Test func interruptionResumesOnlyWithPermissionAndPriorIntent() {
        let radio = RadioPlayer(preparePlayback: false, defaults: isolatedDefaults())
        radio.play()
        radio.interruptionBegan()
        #expect(radio.isPlaying)
        #expect(radio.playbackState == .paused)
        radio.interruptionEnded(shouldResume: true)
        #expect(radio.isPlaying)
        #expect(radio.playbackState == .connecting)
        radio.interruptionBegan()
        radio.interruptionEnded(shouldResume: false)
        #expect(!radio.isPlaying)
        #expect(radio.playbackState == .paused)
        radio.interruptionBegan()
        radio.interruptionEnded(shouldResume: true)
        #expect(!radio.isPlaying)
    }

    @Test func userPauseDuringInterruptionPreventsAutomaticResume() {
        let radio = RadioPlayer(preparePlayback: false, defaults: isolatedDefaults())
        radio.play()
        radio.interruptionBegan()
        radio.pause()
        radio.interruptionEnded(shouldResume: true)
        #expect(!radio.isPlaying)
        #expect(radio.playbackState == .paused)
    }
}
