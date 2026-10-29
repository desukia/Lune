import AVFoundation
import MediaPlayer
import SwiftUI
import Combine

public enum RepeatMode: Int, CaseIterable, Identifiable, Codable {
    case off = 0
    case all = 1
    case one = 2
    
    public var id: Int { rawValue }
    
    public var iconName: String {
        switch self {
        case .off: return "repeat"
        case .all: return "repeat"
        case .one: return "repeat.1"
        }
    }
}

@MainActor
public final class AudioPlayerManager: ObservableObject {
    public static let shared = AudioPlayerManager()
    
    private let engine = AVAudioEngine()
    private let primaryPlayerNode = AVAudioPlayerNode()
    private let secondaryPlayerNode = AVAudioPlayerNode()
    private let crossfadeMixer = AVAudioMixerNode()
    private var useSecondaryNode: Bool = false
    private var playerNode: AVAudioPlayerNode { useSecondaryNode ? secondaryPlayerNode : primaryPlayerNode }
    private var inactivePlayerNode: AVAudioPlayerNode { useSecondaryNode ? primaryPlayerNode : secondaryPlayerNode }
    private let eq = EqualizerEngine.shared
    private let visualizer = VisualizerEngine.shared
    
    @Published public var currentSong: Song? = nil
    @Published public var isPlaying: Bool = false
    @Published public var currentTime: TimeInterval = 0.0
    @Published public var duration: TimeInterval = 0.0
    @Published public var playbackProgress: Float = 0.0
    @Published public var isShuffleEnabled: Bool = false
    @Published public var repeatMode: RepeatMode = .off
    @Published public var queue: [Song] = []
    @Published public var currentIndex: Int = 0
    public var visualizerBars: [Float] = Array(repeating: 0.1, count: 48)
    
    @Published public var volume: Float = 1.0 {
        didSet {
            engine.mainMixerNode.outputVolume = max(0.0, min(1.0, volume))
        }
    }
    @Published public var playbackSpeed: Float = 1.0 {
        didSet {
            eq.setSpeed(playbackSpeed)
            updateNowPlayingInfo()
        }
    }
    @Published public var isCrossfadeEnabled: Bool = UserDefaults.standard.bool(forKey: "is_crossfade_enabled") {
        didSet { UserDefaults.standard.set(isCrossfadeEnabled, forKey: "is_crossfade_enabled") }
    }
    @Published public var isAutomixEnabled: Bool = UserDefaults.standard.bool(forKey: "is_automix_enabled") {
        didSet { UserDefaults.standard.set(isAutomixEnabled, forKey: "is_automix_enabled") }
    }
    @Published public var isVisualizerEnabled: Bool = UserDefaults.standard.bool(forKey: "is_visualizer_enabled") {
        didSet { UserDefaults.standard.set(isVisualizerEnabled, forKey: "is_visualizer_enabled") }
    }
    @Published public var isFilterEnabled: Bool = false
    
    public var currentOutputDeviceName: String {
        let port = AVAudioSession.sharedInstance().currentRoute.outputs.first
        if let port = port {
            if port.portType == .builtInSpeaker || port.portType == .builtInReceiver {
                return "Speaker".localized
            }
            return port.portName
        }
        return "Speaker".localized
    }
    
    public func toggleFilter() {
        eq.toggleWarmFilter()
        isFilterEnabled = eq.isWarmFilterEnabled
    }
    
    @Published public var sleepTimerMinutesRemaining: Int? = nil
    private var sleepTimer: Timer? = nil
    
    private var audioFile: AVAudioFile? = nil
    private var songStartTime: Date? = nil
    private var timeObserverTimer: Timer? = nil
    private var sampleRate: Double = 44100.0
    private var lengthSamples: AVAudioFramePosition = 0
    private var seekFrame: AVAudioFramePosition = 0
    private var isSeeking: Bool = false
    private var playbackGeneration: Int = 0
    private var isEndingSong: Bool = false
    private var isCrossfading: Bool = false
    private var crossfadeTimer: Timer? = nil
    nonisolated(unsafe) private var isAppInBackground: Bool = false
    
    private init() {
        self.isFilterEnabled = eq.isWarmFilterEnabled
        setupAudioSession()
        setupAudioGraph()
        setupRemoteCommands()
        setupVisualizerTap()
    }
    
    // MARK: - Audio Session & Graph
    
    private func setupAudioSession() {
        do {
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.playback, mode: .default, policy: .longFormAudio, options: [])
            
            NotificationCenter.default.addObserver(
                self,
                selector: #selector(handleInterruption),
                name: AVAudioSession.interruptionNotification,
                object: nil
            )
            
            NotificationCenter.default.addObserver(
                self,
                selector: #selector(handleRouteChange),
                name: AVAudioSession.routeChangeNotification,
                object: nil
            )
            
            NotificationCenter.default.addObserver(
                self,
                selector: #selector(handleEngineConfigurationChange),
                name: .AVAudioEngineConfigurationChange,
                object: engine
            )
            
            NotificationCenter.default.addObserver(
                forName: UIApplication.didEnterBackgroundNotification,
                object: nil,
                queue: .main
            ) { [weak self] _ in
                self?.isAppInBackground = true
            }
            
            NotificationCenter.default.addObserver(
                forName: UIApplication.willEnterForegroundNotification,
                object: nil,
                queue: .main
            ) { [weak self] _ in
                self?.isAppInBackground = false
            }
        } catch {
            print("Failed to configure audio session: \(error)")
        }
    }
    
    private func setupAudioGraph() {
        engine.attach(primaryPlayerNode)
        engine.attach(secondaryPlayerNode)
        engine.attach(crossfadeMixer)
        engine.attach(eq.eqUnit)
        engine.attach(eq.filterUnit)
        engine.attach(eq.reverbUnit)
        engine.attach(eq.timePitchUnit)
        
        engine.connect(primaryPlayerNode, to: crossfadeMixer, format: nil)
        engine.connect(secondaryPlayerNode, to: crossfadeMixer, format: nil)
        engine.connect(crossfadeMixer, to: eq.eqUnit, format: nil)
        engine.connect(eq.eqUnit, to: eq.filterUnit, format: nil)
        engine.connect(eq.filterUnit, to: eq.reverbUnit, format: nil)
        engine.connect(eq.reverbUnit, to: eq.timePitchUnit, format: nil)
        engine.connect(eq.timePitchUnit, to: engine.mainMixerNode, format: nil)
    }
    
    private func setupVisualizerTap() {
        let mixer = engine.mainMixerNode
        mixer.installTap(onBus: 0, bufferSize: 1024, format: nil) { [weak self] buffer, _ in
            guard let self = self, !self.isAppInBackground else { return }
            self.visualizer.processAudioBuffer(buffer)
        }
    }
    
    // MARK: - Queue & Playback Control
    
    public func playQueue(_ songs: [Song], startingAt index: Int = 0) {
        guard !songs.isEmpty else { return }
        if songs.count == 1 {
            let all = MusicLibraryManager.shared.allSongs
            if all.count > 1 {
                let continuation = LuneAiEngine.shared.generateSmartShuffle(all, startingSong: songs[0])
                    .filter { $0.id != songs[0].id }
                self.queue = [songs[0]] + continuation
                self.currentIndex = 0
                playSong(songs[0])
                return
            }
        }
        self.queue = songs
        self.currentIndex = max(0, min(songs.count - 1, index))
        playSong(songs[currentIndex])
    }
    
    public func playSong(_ song: Song) {
        if let current = currentSong {
            LuneAiEngine.shared.onSongSkipped(
                current,
                playedSeconds: currentTime,
                totalDurationSeconds: duration
            )
        }
        
        var playingSong = song
        playingSong.isFavorite = DataStore.shared.isFavorite(songId: song.id)
        self.currentSong = playingSong
        self.duration = song.duration
        self.currentTime = 0.0
        self.playbackProgress = 0.0
        self.songStartTime = Date()
        
        if queue.isEmpty || !queue.contains(where: { $0.id == song.id }) {
            let all = MusicLibraryManager.shared.allSongs
            if all.count > 1 {
                let smartQueue = LuneAiEngine.shared.generateSmartShuffle(all, startingSong: song)
                self.queue = smartQueue.isEmpty ? all : smartQueue
                self.currentIndex = self.queue.firstIndex(where: { $0.id == song.id }) ?? 0
            } else if !all.isEmpty {
                self.queue = all
                self.currentIndex = all.firstIndex(where: { $0.id == song.id }) ?? 0
            } else {
                self.queue = [song]
                self.currentIndex = 0
            }
        } else {
            self.currentIndex = queue.firstIndex(where: { $0.id == song.id }) ?? 0
            if queue.count <= 1 {
                let all = MusicLibraryManager.shared.allSongs
                if all.count > 1 {
                    let continuation = LuneAiEngine.shared.generateSmartShuffle(all, startingSong: song)
                        .filter { $0.id != song.id }
                    self.queue = [song] + continuation
                    self.currentIndex = 0
                }
            }
        }
        
        do {
            try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .default, policy: .longFormAudio, options: [])
            try? AVAudioSession.sharedInstance().setActive(true)
            if !engine.isRunning {
                try engine.start()
            }
            
            cancelCrossfade()
            playbackGeneration += 1
            primaryPlayerNode.stop()
            secondaryPlayerNode.stop()
            primaryPlayerNode.volume = 1.0
            secondaryPlayerNode.volume = 1.0
            
            let file = try AVAudioFile(forReading: song.url)
            self.audioFile = file
            self.sampleRate = file.processingFormat.sampleRate
            self.lengthSamples = file.length
            self.seekFrame = 0
            if file.processingFormat.sampleRate > 0 && file.length > 0 {
                let exactDuration = Double(file.length) / file.processingFormat.sampleRate
                if exactDuration > 0.5 {
                    self.duration = exactDuration
                }
            }
            self.isEndingSong = false
            
            scheduleBuffer(from: 0)
            playerNode.play()
            self.isPlaying = true
            
            startTimeObserver()
            updateNowPlayingInfo()
            
            LuneAiEngine.shared.onSongStarted(song)
        } catch {
            print("Failed to play song '\(song.title)': \(error)")
            if song.url.isFileURL && !FileManager.default.fileExists(atPath: song.url.path) {
                MusicLibraryManager.shared.deleteSong(song)
            } else if queue.count > 1 {
                next()
            }
        }
    }
    
    private func scheduleBuffer(from frame: AVAudioFramePosition) {
        guard let file = audioFile else { return }
        let totalFrames = file.length
        guard frame < totalFrames else {
            handleSongEnded()
            return
        }
        
        let framesToRead = AVAudioFrameCount(totalFrames - frame)
        file.framePosition = frame
        
        let currentGeneration = playbackGeneration
        
        playerNode.scheduleSegment(
            file,
            startingFrame: frame,
            frameCount: framesToRead,
            at: nil,
            completionCallbackType: .dataPlayedBack
        ) { [weak self] callbackType in
            Task { @MainActor [weak self] in
                guard let self = self else { return }
                guard self.playbackGeneration == currentGeneration else { return }
                guard !self.isSeeking else { return }
                guard callbackType == .dataPlayedBack else { return }
                
                self.playbackGeneration += 1
                self.handleSongEnded()
            }
        }
    }
    
    public func togglePlayPause() {
        if isPlaying {
            pause()
        } else {
            resume()
        }
    }
    
    private func syncCurrentTimeFromNode() {
        if let nodeTime = playerNode.lastRenderTime,
           let playerTime = playerNode.playerTime(forNodeTime: nodeTime) {
            let seconds = Double(playerTime.sampleTime + seekFrame) / max(1.0, sampleRate)
            if seconds >= 0 && seconds <= duration {
                self.currentTime = seconds
                self.playbackProgress = Float(seconds / max(1.0, duration))
            }
        }
    }
    
    public func resume() {
        guard currentSong != nil else { return }
        try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .default, policy: .longFormAudio, options: [])
        try? AVAudioSession.sharedInstance().setActive(true)
        if !engine.isRunning { try? engine.start() }
        guard engine.isRunning else { return }
        playerNode.play()
        isPlaying = true
        startTimeObserver()
        updateNowPlayingInfo()
    }
    
    public func pause() {
        cancelCrossfade()
        inactivePlayerNode.stop()
        inactivePlayerNode.volume = 1.0
        playerNode.volume = 1.0
        syncCurrentTimeFromNode()
        playerNode.pause()
        engine.pause()
        isPlaying = false
        stopTimeObserver()
        updateNowPlayingInfo()
    }
    
    public func stop() {
        cancelCrossfade()
        primaryPlayerNode.stop()
        secondaryPlayerNode.stop()
        primaryPlayerNode.volume = 1.0
        secondaryPlayerNode.volume = 1.0
        engine.pause()
        isPlaying = false
        stopTimeObserver()
        currentSong = nil
        currentTime = 0.0
        playbackProgress = 0.0
        updateNowPlayingInfo()
    }
    
    public func nextSong() {
        next()
    }
    
    public func next() {
        if queue.isEmpty {
            let all = MusicLibraryManager.shared.allSongs
            if !all.isEmpty {
                self.queue = all
                if let current = currentSong {
                    self.currentIndex = all.firstIndex(where: { $0.id == current.id }) ?? 0
                }
            }
        }
        guard !queue.isEmpty else { return }
        
        if repeatMode == .one {
            if let song = currentSong {
                playSong(song)
            }
            return
        }
        
        if isShuffleEnabled {
            if queue.count <= 1 {
                let all = MusicLibraryManager.shared.allSongs
                if all.count > 1, let current = currentSong {
                    let smart = LuneAiEngine.shared.generateSmartShuffle(all, startingSong: current)
                    if !smart.isEmpty {
                        self.queue = smart
                        self.currentIndex = 0
                    }
                }
            }
            var nextIdx = Int.random(in: 0..<queue.count)
            if queue.count > 1 && nextIdx == currentIndex {
                nextIdx = (currentIndex + 1) % queue.count
            }
            currentIndex = nextIdx
            playSong(queue[currentIndex])
            return
        }
        
        if currentIndex + 1 < queue.count {
            currentIndex += 1
            playSong(queue[currentIndex])
        } else if repeatMode == .all {
            currentIndex = 0
            playSong(queue[0])
        } else {
            let all = MusicLibraryManager.shared.allSongs
            if let current = currentSong, all.count > 1 {
                if let predicted = LuneAiEngine.shared.predictNextSong(
                    current: current,
                    history: Array(queue.suffix(25)),
                    pool: all
                ) {
                    queue.append(predicted)
                    currentIndex = queue.count - 1
                    playSong(predicted)
                    return
                }
                let fallbackPool = all.filter { $0.id != current.id }
                if let nextSuggested = LuneAiEngine.shared.generateSmartShuffle(fallbackPool).first {
                    queue.append(nextSuggested)
                    currentIndex = queue.count - 1
                    playSong(nextSuggested)
                    return
                }
            }
            currentIndex = 0
            playSong(queue[0])
        }
    }
    
    public func previous() {
        if queue.isEmpty {
            let all = MusicLibraryManager.shared.allSongs
            if !all.isEmpty {
                self.queue = all
                if let current = currentSong {
                    self.currentIndex = all.firstIndex(where: { $0.id == current.id }) ?? 0
                }
            }
        }
        guard !queue.isEmpty else { return }
        
        if currentTime > 3.0 {
            seek(to: 0.0)
            return
        }
        
        if isShuffleEnabled {
            var prevIdx = Int.random(in: 0..<queue.count)
            if queue.count > 1 && prevIdx == currentIndex {
                prevIdx = (currentIndex - 1 + queue.count) % queue.count
            }
            currentIndex = prevIdx
            playSong(queue[currentIndex])
            return
        }
        
        if currentIndex > 0 {
            currentIndex -= 1
            playSong(queue[currentIndex])
        } else {
            currentIndex = queue.count - 1
            playSong(queue[currentIndex])
        }
    }
    
    public func seek(to seconds: TimeInterval) {
        guard audioFile != nil else { return }
        cancelCrossfade()
        inactivePlayerNode.stop()
        inactivePlayerNode.volume = 1.0
        playerNode.volume = 1.0
        isSeeking = true
        playbackGeneration += 1
        let targetSeconds = max(0, min(duration, seconds))
        let targetFrame = AVAudioFramePosition(targetSeconds * sampleRate)
        
        playerNode.stop()
        seekFrame = targetFrame
        currentTime = targetSeconds
        playbackProgress = duration > 0 ? Float(targetSeconds / duration) : 0
        
        scheduleBuffer(from: targetFrame)
        if isPlaying {
            playerNode.play()
        }
        isSeeking = false
        updateNowPlayingInfo()
    }
    
    private func handleSongEnded() {
        guard !isEndingSong else { return }
        isEndingSong = true
        defer { isEndingSong = false }
        if let current = currentSong {
            LuneAiEngine.shared.onSongCompleted(current)
        }
        next()
    }
    
    public func toggleShuffle() {
        isShuffleEnabled.toggle()
        if isShuffleEnabled {
            if let current = currentSong {
                queue = LuneAiEngine.shared.generateSmartShuffle(queue, startingSong: current)
                currentIndex = queue.firstIndex(where: { $0.id == current.id }) ?? 0
            } else {
                queue.shuffle()
            }
        }
    }
    
    public func cycleRepeatMode() {
        let nextRaw = (repeatMode.rawValue + 1) % 3
        repeatMode = RepeatMode(rawValue: nextRaw) ?? .off
    }
    
    // MARK: - Sleep Timer
    
    public func setSleepTimer(minutes: Int) {
        sleepTimer?.invalidate()
        guard minutes > 0 else {
            sleepTimerMinutesRemaining = nil
            return
        }
        sleepTimerMinutesRemaining = minutes
        sleepTimer = Timer.scheduledTimer(withTimeInterval: 60.0, repeats: true) { [weak self] timer in
            Task { @MainActor [weak self] in
                guard let self = self else { return }
                if let rem = self.sleepTimerMinutesRemaining, rem > 1 {
                    self.sleepTimerMinutesRemaining = rem - 1
                } else {
                    timer.invalidate()
                    self.sleepTimerMinutesRemaining = nil
                    self.pause()
                }
            }
        }
    }
    
    public func cancelSleepTimer() {
        setSleepTimer(minutes: 0)
    }
    
    // MARK: - Time Observer & Crossfade / Automix
    
    private func cancelCrossfade() {
        crossfadeTimer?.invalidate()
        crossfadeTimer = nil
        isCrossfading = false
    }
    
    private func resolveNextSongForAutoAdvance() -> (song: Song, newIndex: Int)? {
        if queue.isEmpty {
            let all = MusicLibraryManager.shared.allSongs
            if !all.isEmpty {
                self.queue = all
                if let current = currentSong {
                    self.currentIndex = all.firstIndex(where: { $0.id == current.id }) ?? 0
                }
            }
        }
        guard !queue.isEmpty else { return nil }
        
        if repeatMode == .one, let current = currentSong {
            return (current, currentIndex)
        }
        
        if isAutomixEnabled, let current = currentSong {
            let upcoming = (currentIndex + 1 < queue.count) ? Array(queue[(currentIndex + 1)...]) : []
            let pool = upcoming.isEmpty ? MusicLibraryManager.shared.allSongs : upcoming
            if let harmonic = LuneAiEngine.shared.predictNextSong(
                current: current,
                history: Array(queue.suffix(25)),
                pool: pool
            ) {
                if let existingIdx = queue.firstIndex(where: { $0.id == harmonic.id }) {
                    return (harmonic, existingIdx)
                } else {
                    queue.append(harmonic)
                    return (harmonic, queue.count - 1)
                }
            }
        }
        
        if isShuffleEnabled {
            var nextIdx = Int.random(in: 0..<queue.count)
            if queue.count > 1 && nextIdx == currentIndex {
                nextIdx = (currentIndex + 1) % queue.count
            }
            return (queue[nextIdx], nextIdx)
        }
        
        if currentIndex + 1 < queue.count {
            let idx = currentIndex + 1
            return (queue[idx], idx)
        } else if repeatMode == .all {
            return (queue[0], 0)
        } else {
            let all = MusicLibraryManager.shared.allSongs
            if let current = currentSong, all.count > 1,
               let predicted = LuneAiEngine.shared.predictNextSong(
                current: current,
                history: Array(queue.suffix(25)),
                pool: all
               ) {
                queue.append(predicted)
                return (predicted, queue.count - 1)
            }
            return (queue[0], 0)
        }
    }
    
    private func beginCrossfadeTransition(to nextSong: Song, newIndex: Int, fadeDuration: TimeInterval) {
        guard !isCrossfading else { return }
        guard let file = try? AVAudioFile(forReading: nextSong.url) else {
            currentIndex = newIndex
            playSong(nextSong)
            return
        }
        
        isCrossfading = true
        if let finished = currentSong {
            LuneAiEngine.shared.onSongCompleted(finished)
        }
        
        let outgoingNode = playerNode
        useSecondaryNode.toggle()
        let incomingNode = playerNode
        
        playbackGeneration += 1
        let currentGen = playbackGeneration
        
        incomingNode.stop()
        incomingNode.volume = 0.0
        
        self.currentIndex = newIndex
        var playingSong = nextSong
        playingSong.isFavorite = DataStore.shared.isFavorite(songId: nextSong.id)
        self.currentSong = playingSong
        self.audioFile = file
        self.sampleRate = file.processingFormat.sampleRate
        self.lengthSamples = file.length
        self.seekFrame = 0
        if file.processingFormat.sampleRate > 0 && file.length > 0 {
            let exactDuration = Double(file.length) / file.processingFormat.sampleRate
            self.duration = exactDuration > 0.5 ? exactDuration : nextSong.duration
        } else {
            self.duration = nextSong.duration
        }
        self.currentTime = 0.0
        self.playbackProgress = 0.0
        self.songStartTime = Date()
        self.isEndingSong = false
        
        let totalFrames = file.length
        if totalFrames > 0 {
            file.framePosition = 0
            incomingNode.scheduleSegment(
                file,
                startingFrame: 0,
                frameCount: AVAudioFrameCount(totalFrames),
                at: nil,
                completionCallbackType: .dataPlayedBack
            ) { [weak self] callbackType in
                Task { @MainActor [weak self] in
                    guard let self = self else { return }
                    guard self.playbackGeneration == currentGen else { return }
                    guard !self.isSeeking else { return }
                    guard callbackType == .dataPlayedBack else { return }
                    self.playbackGeneration += 1
                    self.handleSongEnded()
                }
            }
        }
        
        incomingNode.play()
        self.isPlaying = true
        updateNowPlayingInfo()
        LuneAiEngine.shared.onSongStarted(nextSong)
        
        let stepInterval: TimeInterval = 0.05
        let totalSteps = max(1, Int(fadeDuration / stepInterval))
        var step = 0
        
        crossfadeTimer?.invalidate()
        crossfadeTimer = Timer.scheduledTimer(withTimeInterval: stepInterval, repeats: true) { [weak self] timer in
            Task { @MainActor [weak self] in
                guard let self = self else {
                    timer.invalidate()
                    return
                }
                step += 1
                let progress = min(1.0, Float(step) / Float(totalSteps))
                incomingNode.volume = progress
                outgoingNode.volume = max(0.0, 1.0 - progress)
                
                if step >= totalSteps {
                    timer.invalidate()
                    self.crossfadeTimer = nil
                    outgoingNode.stop()
                    outgoingNode.volume = 1.0
                    incomingNode.volume = 1.0
                    self.isCrossfading = false
                }
            }
        }
    }
    
    private func startTimeObserver() {
        stopTimeObserver()
        timeObserverTimer = Timer.scheduledTimer(withTimeInterval: 0.25, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in
                guard let self = self, self.isPlaying, !self.isSeeking else { return }
                if let nodeTime = self.playerNode.lastRenderTime,
                   let playerTime = self.playerNode.playerTime(forNodeTime: nodeTime) {
                    let seconds = Double(playerTime.sampleTime + self.seekFrame) / self.sampleRate
                    if seconds >= 0 && seconds <= self.duration {
                        self.currentTime = seconds
                        self.playbackProgress = Float(seconds / max(1.0, self.duration))
                    } else if seconds > self.duration {
                        self.currentTime = self.duration
                        self.playbackProgress = 1.0
                    }
                    
                    let fadeSeconds = self.isCrossfadeEnabled
                        ? max(1.5, min(8.0, SettingsManager.shared.crossfadeSeconds))
                        : (self.isAutomixEnabled ? 2.5 : 0.0)
                    
                    if (self.isCrossfadeEnabled || self.isAutomixEnabled),
                       !self.isCrossfading,
                       self.repeatMode != .one,
                       self.duration > (fadeSeconds + 4.0),
                       seconds >= (self.duration - fadeSeconds),
                       let nextTarget = self.resolveNextSongForAutoAdvance() {
                        self.beginCrossfadeTransition(to: nextTarget.song, newIndex: nextTarget.newIndex, fadeDuration: fadeSeconds)
                        return
                    }
                    
                    if self.duration > 1.0 && seconds >= (self.duration - 0.35) && !self.isCrossfading {
                        self.playbackGeneration += 1
                        self.handleSongEnded()
                    }
                } else if self.duration > 1.0 && self.currentTime > 1.0 && !self.playerNode.isPlaying && !self.isSeeking && !self.isCrossfading {
                    self.playbackGeneration += 1
                    self.handleSongEnded()
                }
            }
        }
    }
    
    private func stopTimeObserver() {
        timeObserverTimer?.invalidate()
        timeObserverTimer = nil
    }
    
    // MARK: - Lock Screen & Remote Controls
    
    private func setupRemoteCommands() {
        UIApplication.shared.beginReceivingRemoteControlEvents()
        let commandCenter = MPRemoteCommandCenter.shared()
        
        commandCenter.playCommand.isEnabled = true
        commandCenter.playCommand.addTarget { [weak self] _ in
            Task { @MainActor [weak self] in self?.resume() }
            return .success
        }
        commandCenter.pauseCommand.isEnabled = true
        commandCenter.pauseCommand.addTarget { [weak self] _ in
            Task { @MainActor [weak self] in self?.pause() }
            return .success
        }
        commandCenter.togglePlayPauseCommand.isEnabled = true
        commandCenter.togglePlayPauseCommand.addTarget { [weak self] _ in
            Task { @MainActor [weak self] in self?.togglePlayPause() }
            return .success
        }
        commandCenter.nextTrackCommand.isEnabled = true
        commandCenter.nextTrackCommand.addTarget { [weak self] _ in
            Task { @MainActor [weak self] in self?.next() }
            return .success
        }
        commandCenter.previousTrackCommand.isEnabled = true
        commandCenter.previousTrackCommand.addTarget { [weak self] _ in
            Task { @MainActor [weak self] in self?.previous() }
            return .success
        }
        commandCenter.changePlaybackPositionCommand.isEnabled = true
        commandCenter.changePlaybackPositionCommand.addTarget { [weak self] event in
            guard let posEvent = event as? MPChangePlaybackPositionCommandEvent else { return .commandFailed }
            Task { @MainActor [weak self] in self?.seek(to: posEvent.positionTime) }
            return .success
        }
    }
    
    private func updateNowPlayingInfo() {
        let center = MPNowPlayingInfoCenter.default()
        guard let song = currentSong else {
            center.nowPlayingInfo = nil
            center.playbackState = .stopped
            return
        }
        var info: [String: Any] = [
            MPMediaItemPropertyTitle: song.title,
            MPMediaItemPropertyArtist: song.artist,
            MPMediaItemPropertyAlbumTitle: song.album,
            MPMediaItemPropertyPlaybackDuration: duration,
            MPNowPlayingInfoPropertyElapsedPlaybackTime: currentTime,
            MPNowPlayingInfoPropertyPlaybackRate: isPlaying ? 1.0 : 0.0,
            MPNowPlayingInfoPropertyDefaultPlaybackRate: 1.0,
            MPNowPlayingInfoPropertyMediaType: MPNowPlayingInfoMediaType.audio.rawValue,
            MPNowPlayingInfoPropertyIsLiveStream: false
        ]
        
        if let image = ArtworkCache.shared.image(for: song.id, data: song.artworkData) {
            info[MPMediaItemPropertyArtwork] = MPMediaItemArtwork(boundsSize: image.size) { _ in image }
        }
        center.nowPlayingInfo = info
        center.playbackState = isPlaying ? .playing : .paused
    }
    
    @objc private func handleInterruption(notification: Notification) {
        guard let userInfo = notification.userInfo,
              let typeValue = userInfo[AVAudioSessionInterruptionTypeKey] as? UInt,
              let type = AVAudioSession.InterruptionType(rawValue: typeValue) else { return }
        
        let optionsValue = userInfo[AVAudioSessionInterruptionOptionKey] as? UInt
        Task { @MainActor [weak self] in
            guard let self = self else { return }
            if type == .began {
                self.pause()
            } else if type == .ended, let optionsValue = optionsValue {
                let options = AVAudioSession.InterruptionOptions(rawValue: optionsValue)
                if options.contains(.shouldResume) {
                    self.resume()
                }
            }
        }
    }
    
    @objc private func handleRouteChange(notification: Notification) {
        guard let userInfo = notification.userInfo,
              let reasonValue = userInfo[AVAudioSessionRouteChangeReasonKey] as? UInt,
              let reason = AVAudioSession.RouteChangeReason(rawValue: reasonValue) else { return }
        
        if reason == .oldDeviceUnavailable {
            Task { @MainActor [weak self] in
                self?.pause()
            }
        }
    }
    
    @objc private func handleEngineConfigurationChange(notification: Notification) {
        Task { @MainActor [weak self] in
            guard let self = self, self.isPlaying else { return }
            do {
                if !self.engine.isRunning {
                    try self.engine.start()
                    self.playerNode.play()
                }
            } catch {
                print("Failed to restart audio engine on configuration change: \(error)")
            }
        }
    }
}
