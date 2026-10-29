import Foundation

public final class DataStore: @unchecked Sendable {
    public static let shared = DataStore()
    
    private let lock = NSLock()
    private let ioQueue = DispatchQueue(label: "com.lune.datastore.io", qos: .utility)
    private var playlists: [Playlist] = []
    private var favorites: Set<Int64> = []
    private var hiddenSongIds: Set<Int64> = []
    private var stats: [String: PlaybackStats] = [:]
    
    private let playlistsFileURL: URL
    private let favoritesFileURL: URL
    private let hiddenFileURL: URL
    private let statsFileURL: URL
    
    private init() {
        let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
        try? FileManager.default.createDirectory(at: appSupport, withIntermediateDirectories: true)
        
        self.playlistsFileURL = appSupport.appendingPathComponent("playlists.json")
        self.favoritesFileURL = appSupport.appendingPathComponent("favorites.json")
        self.hiddenFileURL = appSupport.appendingPathComponent("hidden_songs.json")
        self.statsFileURL = appSupport.appendingPathComponent("playback_stats.json")
        
        load()
    }
    
    private func load() {
        lock.lock()
        defer { lock.unlock() }
        
        if let data = try? Data(contentsOf: playlistsFileURL),
           let list = try? JSONDecoder().decode([Playlist].self, from: data) {
            self.playlists = list
        }
        
        if let data = try? Data(contentsOf: favoritesFileURL),
           let set = try? JSONDecoder().decode(Set<Int64>.self, from: data) {
            self.favorites = set
        }
        
        if let data = try? Data(contentsOf: hiddenFileURL),
           let set = try? JSONDecoder().decode(Set<Int64>.self, from: data) {
            self.hiddenSongIds = set
        }
        
        if let data = try? Data(contentsOf: statsFileURL),
           let dict = try? JSONDecoder().decode([String: PlaybackStats].self, from: data) {
            self.stats = dict
        }
    }
    
    private func persist<T: Encodable & Sendable>(_ value: T, to url: URL) {
        ioQueue.async {
            guard let encoded = try? JSONEncoder().encode(value) else { return }
            try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            try? encoded.write(to: url, options: .atomic)
        }
    }
    
    // MARK: - Playlists
    
    public func getAllPlaylists() -> [Playlist] {
        lock.lock()
        defer { lock.unlock() }
        return playlists
    }
    
    public func createPlaylist(name: String) -> Playlist {
        lock.lock()
        let playlist = Playlist(name: name)
        playlists.append(playlist)
        lock.unlock()
        savePlaylists()
        return playlist
    }
    
    public func deletePlaylist(id: Int64) {
        lock.lock()
        playlists.removeAll { $0.id == id }
        lock.unlock()
        savePlaylists()
    }
    
    public func addSongToPlaylist(playlistId: Int64, songId: Int64) {
        lock.lock()
        if let idx = playlists.firstIndex(where: { $0.id == playlistId }) {
            if !playlists[idx].songIds.contains(songId) {
                playlists[idx].songIds.append(songId)
            }
        }
        lock.unlock()
        savePlaylists()
    }
    
    public func removeSongFromPlaylist(playlistId: Int64, songId: Int64) {
        lock.lock()
        if let idx = playlists.firstIndex(where: { $0.id == playlistId }) {
            playlists[idx].songIds.removeAll { $0 == songId }
        }
        lock.unlock()
        savePlaylists()
    }
    
    public func removeSongFromAllPlaylists(songId: Int64) {
        lock.lock()
        for i in playlists.indices {
            playlists[i].songIds.removeAll { $0 == songId }
        }
        lock.unlock()
        savePlaylists()
    }
    
    public func reorderPlaylist(playlistId: Int64, newSongIds: [Int64]) {
        lock.lock()
        if let idx = playlists.firstIndex(where: { $0.id == playlistId }) {
            playlists[idx].songIds = newSongIds
        }
        lock.unlock()
        savePlaylists()
    }
    
    private func savePlaylists() {
        lock.lock()
        let copy = playlists
        lock.unlock()
        persist(copy, to: playlistsFileURL)
    }
    
    // MARK: - Favorites
    
    public func isFavorite(songId: Int64) -> Bool {
        lock.lock()
        defer { lock.unlock() }
        return favorites.contains(songId)
    }
    
    public func setFavorite(songId: Int64, isFavorite: Bool) {
        lock.lock()
        if isFavorite {
            favorites.insert(songId)
        } else {
            favorites.remove(songId)
        }
        let copy = favorites
        lock.unlock()
        persist(copy, to: favoritesFileURL)
    }
    
    // MARK: - Hidden Songs (Deleted System or Blacklisted Songs)
    
    public func isSongHidden(id: Int64) -> Bool {
        lock.lock()
        defer { lock.unlock() }
        return hiddenSongIds.contains(id)
    }
    
    public func hideSong(id: Int64) {
        lock.lock()
        hiddenSongIds.insert(id)
        let copy = hiddenSongIds
        lock.unlock()
        persist(copy, to: hiddenFileURL)
    }
    
    public func unhideSong(id: Int64) {
        lock.lock()
        hiddenSongIds.remove(id)
        let copy = hiddenSongIds
        lock.unlock()
        persist(copy, to: hiddenFileURL)
    }
    
    // MARK: - Playback Stats
    
    public func recordPlay(songId: Int64, durationMs: Int64) {
        lock.lock()
        let key = "SONG_\(songId)"
        var entry = stats[key] ?? PlaybackStats(id: key, type: "SONG")
        entry.playCount += 1
        entry.totalTimeMs += durationMs
        entry.lastPlayed = Date()
        stats[key] = entry
        let copy = stats
        lock.unlock()
        persist(copy, to: statsFileURL)
    }
    
    public func getTopSongsStats(limit: Int = 10) -> [PlaybackStats] {
        lock.lock()
        defer { lock.unlock() }
        return stats.values
            .filter { $0.type == "SONG" }
            .sorted { $0.playCount > $1.playCount }
            .prefix(limit)
            .map { $0 }
    }
}
