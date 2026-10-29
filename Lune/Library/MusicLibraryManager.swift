import Foundation
import MediaPlayer
import AVFoundation
import SwiftUI
import Combine
import UIKit

@MainActor
public final class MusicLibraryManager: ObservableObject {
    public static let shared = MusicLibraryManager()
    
    @Published public var allSongs: [Song] = []
    @Published public var recentlyAddedSongs: [Song] = []
    @Published public var albums: [Album] = []
    @Published public var artists: [Artist] = []
    @Published public var genres: [String] = []
    @Published public var folders: [String: [Song]] = [:]
    @Published public var isLoading: Bool = false
    @Published public var searchQuery: String = ""
    
    public var favoriteSongs: [Song] {
        allSongs.filter { $0.isFavorite }
    }
    
    public var playlists: [Playlist] {
        DataStore.shared.getAllPlaylists()
    }
    
    private let documentsURL: URL
    private let musicFolderURL: URL
    private let cacheURL: URL
    private var cache: [String: CachedSong] = [:]
    private var scanTask: Task<Void, Never>?
    private var rescanRequested = false
    
    private init() {
        let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first!
        self.documentsURL = docs
        self.musicFolderURL = docs.appendingPathComponent("Music", isDirectory: true)
        try? FileManager.default.createDirectory(at: musicFolderURL, withIntermediateDirectories: true)
        let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
        try? FileManager.default.createDirectory(at: support, withIntermediateDirectories: true)
        self.cacheURL = support.appendingPathComponent("library_cache.plist")
    }
    
    // MARK: - Library Scanning
    
    public func scanLibrary() async {
        if let running = scanTask {
            rescanRequested = true
            await running.value
            return
        }
        let task = Task {
            repeat {
                rescanRequested = false
                await performScan()
            } while rescanRequested
            scanTask = nil
        }
        scanTask = task
        await task.value
    }
    
    private func performScan() async {
        isLoading = true
        defer { isLoading = false }
        
        // Mostra a biblioteca salva antes de olhar os arquivos
        if cache.isEmpty {
            cache = await Self.readCache(cacheURL)
            if allSongs.isEmpty && !cache.isEmpty {
                publish(cache.values.map { entry in
                    entry.isLocal ? entry.song.relocated(to: documentsURL.appendingPathComponent(entry.key)) : entry.song
                })
            }
        }
        
        let isFirstLoad = allSongs.isEmpty
        let files = await Self.listAudioFiles(in: documentsURL)
        var newCache: [String: CachedSong] = [:]
        var songs: [Song] = []
        var pending: [AudioFile] = []
        var changed = false
        
        for file in files {
            if let entry = cache[file.key], entry.size == file.size, entry.modified == file.modified {
                newCache[file.key] = entry
                songs.append(entry.song.relocated(to: file.url))
            } else {
                pending.append(file)
            }
        }
        
        // Lê os arquivos novos em paralelo, fora da thread principal
        await withTaskGroup(of: (AudioFile, Song?).self) { group in
            var queue = pending.makeIterator()
            for _ in 0..<6 {
                guard let file = queue.next() else { break }
                group.addTask { (file, await Self.parseAudioFile(at: file.url, dateAdded: file.created)) }
            }
            
            var parsed = 0
            for await (file, song) in group {
                if let nextFile = queue.next() {
                    group.addTask { (nextFile, await Self.parseAudioFile(at: nextFile.url, dateAdded: nextFile.created)) }
                }
                guard let song = song else { continue }
                newCache[file.key] = CachedSong(key: file.key, isLocal: true, size: file.size, modified: file.modified, song: song)
                songs.append(song)
                changed = true
                parsed += 1
                if isFirstLoad && parsed % 40 == 0 {
                    publish(songs, refreshMixes: false)
                }
            }
        }
        
        if MPMediaLibrary.authorizationStatus() == .authorized {
            for entry in await Self.scanSystemMediaLibrary(cache: cache) {
                if cache[entry.key] == nil { changed = true }
                newCache[entry.key] = entry
                songs.append(entry.song)
            }
        }
        
        changed = changed || newCache.count != cache.count
        cache = newCache
        publish(songs)
        if isFirstLoad { LuneAiEngine.shared.refreshMixes(allSongs: allSongs) }
        if changed { Self.writeCache(newCache, to: cacheURL) }
    }
    
    private func publish(_ songs: [Song], refreshMixes: Bool = true) {
        let lyrics = Dictionary(allSongs.compactMap { song in song.lyrics.map { (song.id, $0) } }, uniquingKeysWith: { first, _ in first })
        let visible: [Song] = songs.compactMap { original in
            guard !DataStore.shared.isSongHidden(id: original.id) else { return nil }
            var song = original
            song.isFavorite = DataStore.shared.isFavorite(songId: song.id)
            song.lyrics = song.lyrics ?? lyrics[song.id]
            return song
        }
        // IDs repetidos deixam buracos nas listas do SwiftUI
        let unique = Dictionary(grouping: visible, by: { $0.id })
            .compactMap { $0.value.min(by: { $0.path < $1.path }) }
            .sorted { $0.title.localizedCaseInsensitiveCompare($1.title) == .orderedAscending }
        
        guard unique != allSongs else { return }
        allSongs = unique
        recentlyAddedSongs = unique.sorted { $0.dateAdded > $1.dateAdded }
        rebuildCollections(from: unique)
        if refreshMixes { LuneAiEngine.shared.refreshMixes(allSongs: unique) }
    }
    
    nonisolated private static func readCache(_ url: URL) async -> [String: CachedSong] {
        await Task.detached(priority: .userInitiated) { () -> [String: CachedSong] in
            guard let data = try? Data(contentsOf: url),
                  let entries = try? PropertyListDecoder().decode([CachedSong].self, from: data) else { return [:] }
            return Dictionary(entries.map { ($0.key, $0) }, uniquingKeysWith: { first, _ in first })
        }.value
    }
    
    nonisolated private static func writeCache(_ cache: [String: CachedSong], to url: URL) {
        let entries = Array(cache.values)
        Task.detached(priority: .utility) {
            let encoder = PropertyListEncoder()
            encoder.outputFormat = .binary
            guard let data = try? encoder.encode(entries) else { return }
            try? data.write(to: url, options: .atomic)
        }
    }
    
    nonisolated private static func listAudioFiles(in dir: URL) async -> [AudioFile] {
        await Task.detached(priority: .userInitiated) { () -> [AudioFile] in
            let supported: Set<String> = ["mp3", "m4a", "flac", "wav", "aac", "alac", "aif", "aiff", "ogg", "opus"]
            let keys: Set<URLResourceKey> = [.contentModificationDateKey, .creationDateKey, .fileSizeKey]
            let base = dir.resolvingSymlinksInPath().path
            let enumerator = FileManager.default.enumerator(at: dir, includingPropertiesForKeys: Array(keys), options: [.skipsHiddenFiles])
            var files: [AudioFile] = []
            while let url = enumerator?.nextObject() as? URL {
                guard supported.contains(url.pathExtension.lowercased()) else { continue }
                let values = try? url.resourceValues(forKeys: keys)
                let path = url.resolvingSymlinksInPath().path
                files.append(AudioFile(
                    url: url,
                    key: String(path.dropFirst(base.count + 1)),
                    size: values?.fileSize ?? 0,
                    modified: values?.contentModificationDate ?? .distantPast,
                    created: values?.creationDate ?? Date()
                ))
            }
            return files
        }.value
    }
    
    nonisolated private static func scanSystemMediaLibrary(cache: [String: CachedSong]) async -> [CachedSong] {
        await Task.detached(priority: .userInitiated) { () -> [CachedSong] in
            var entries: [CachedSong] = []
            for item in MPMediaQuery.songs().items ?? [] {
                guard let url = item.assetURL else { continue }
                let key = "ipod:\(item.persistentID)"
                if let cached = cache[key] {
                    entries.append(cached)
                    continue
                }
                let title = item.title ?? "Unknown Title"
                let artist = item.artist ?? "Unknown Artist"
                let album = item.albumTitle ?? "Unknown Album"
                let song = Song(
                    id: (item.persistentID != 0) ? Int64(bitPattern: item.persistentID) : LuneIdGenerator.songId(url: url, title: title, artist: artist),
                    albumId: (item.albumPersistentID != 0) ? Int64(bitPattern: item.albumPersistentID) : LuneIdGenerator.albumId(album: album, artist: artist),
                    title: title,
                    artist: artist,
                    album: album,
                    duration: item.playbackDuration,
                    url: url,
                    path: url.path,
                    dateAdded: item.dateAdded,
                    artworkData: item.artwork?.image(at: CGSize(width: 256, height: 256))?.jpegData(compressionQuality: 0.70),
                    genre: item.genre,
                    folderName: "Apple Music",
                    lyrics: item.lyrics,
                    format: "M4A",
                    trackNumber: item.albumTrackNumber
                )
                entries.append(CachedSong(key: key, isLocal: false, size: 0, modified: .distantPast, song: song))
            }
            return entries
        }.value
    }
    
    // Capas enormes deixam o carregamento e o cache pesados
    nonisolated private static func downscaled(_ data: Data) -> Data {
        guard data.count > 150_000, let image = UIImage(data: data) else { return data }
        let scale = 600 / max(image.size.width, image.size.height)
        guard scale < 1,
              let thumb = image.preparingThumbnail(of: CGSize(width: image.size.width * scale, height: image.size.height * scale)),
              let jpeg = thumb.jpegData(compressionQuality: 0.85) else { return data }
        return jpeg
    }
    
    nonisolated private static func parseAudioFile(at url: URL, dateAdded: Date) async -> Song? {
        let asset = AVURLAsset(url: url)
        guard let durationCM = try? await asset.load(.duration) else { return nil }
        let duration = CMTimeGetSeconds(durationCM)
        guard duration > 0 else { return nil }
        
        var title = url.deletingPathExtension().lastPathComponent
        var artist = "Unknown Artist"
        var album = "Unknown Album"
        var genre: String? = nil
        var artworkData: Data? = nil
        let lyrics: String? = nil
        let trackNumber = 0
        var isHiRes = false
        var sampleRate: Int? = nil
        var bitDepth: Int? = nil
        
        if let metadata = try? await asset.load(.metadata) {
            for item in metadata {
                guard let key = item.commonKey?.rawValue ?? item.key?.description else { continue }
                if let val = try? await item.load(.stringValue) {
                    switch key {
                    case AVMetadataKey.commonKeyTitle.rawValue: title = val
                    case AVMetadataKey.commonKeyArtist.rawValue: artist = val
                    case AVMetadataKey.commonKeyAlbumName.rawValue: album = val
                    case AVMetadataKey.commonKeyType.rawValue: genre = val
                    default: break
                    }
                }
                if key == AVMetadataKey.commonKeyArtwork.rawValue, let data = try? await item.load(.dataValue) {
                    artworkData = downscaled(data)
                }
            }
        }
        
        if let tracks = try? await asset.loadTracks(withMediaType: .audio), let track = tracks.first {
            if let descriptions = try? await track.load(.formatDescriptions) {
                for desc in descriptions {
                    if let basic = CMAudioFormatDescriptionGetStreamBasicDescription(desc)?.pointee {
                        sampleRate = Int(basic.mSampleRate)
                        bitDepth = Int(basic.mBitsPerChannel)
                        if (basic.mSampleRate >= 96000) || (basic.mBitsPerChannel >= 24) {
                            isHiRes = true
                        }
                    }
                }
            }
        }
        
        let folder = url.deletingLastPathComponent().lastPathComponent
        let format = url.pathExtension.uppercased()
        let isHiFi = isHiRes || format == "FLAC" || format == "ALAC" || format == "WAV"
        let songId = LuneIdGenerator.songId(url: url, title: title, artist: artist)
        let albumId = LuneIdGenerator.albumId(album: album, artist: artist)
        
        return Song(
            id: songId,
            albumId: albumId,
            title: title,
            artist: artist,
            album: album,
            duration: duration,
            url: url,
            path: url.path,
            dateAdded: dateAdded,
            artworkData: artworkData,
            genre: genre,
            folderName: folder.isEmpty ? "Music" : folder,
            isHiFi: isHiFi,
            isFavorite: DataStore.shared.isFavorite(songId: songId),
            lyrics: lyrics,
            format: format,
            trackNumber: trackNumber,
            isHiRes: isHiRes,
            sampleRate: sampleRate,
            bitDepth: bitDepth
        )
    }
    
    // MARK: - File Importer
    
    public func importAudioFiles(from urls: [URL]) async {
        let supportedExtensions = ["mp3", "m4a", "flac", "wav", "aac", "alac", "aif", "aiff", "ogg", "opus"]
        
        for url in urls {
            let shouldStop = url.startAccessingSecurityScopedResource()
            defer { if shouldStop { url.stopAccessingSecurityScopedResource() } }
            
            var isDir: ObjCBool = false
            if FileManager.default.fileExists(atPath: url.path, isDirectory: &isDir), isDir.boolValue {
                let enumerator = FileManager.default.enumerator(at: url, includingPropertiesForKeys: nil, options: [.skipsHiddenFiles])
                while let fileURL = enumerator?.nextObject() as? URL {
                    if supportedExtensions.contains(fileURL.pathExtension.lowercased()) {
                        let dest = musicFolderURL.appendingPathComponent(fileURL.lastPathComponent)
                        try? FileManager.default.removeItem(at: dest)
                        try? FileManager.default.copyItem(at: fileURL, to: dest)
                    }
                }
            } else {
                let dest = musicFolderURL.appendingPathComponent(url.lastPathComponent)
                try? FileManager.default.removeItem(at: dest)
                try? FileManager.default.copyItem(at: url, to: dest)
            }
        }
        await scanLibrary()
    }
    
    // MARK: - Collections Rebuilding
    
    private func rebuildCollections(from songs: [Song]) {
        let albumGroups = Dictionary(grouping: songs, by: { "\($0.album)_\($0.artist)" })
        self.albums = albumGroups.map { _, sList in
            let sample = sList.first!
            return Album(
                id: sample.albumId,
                name: sample.album,
                artist: sample.artist,
                artworkData: sList.compactMap({ $0.artworkData }).first,
                songCount: sList.count
            )
        }.sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
        
        let artistGroups = Dictionary(grouping: songs, by: { $0.artist })
        self.artists = artistGroups.map { name, sList in
            let albumsCount = Set(sList.map { $0.album }).count
            return Artist(
                name: name,
                songCount: sList.count,
                albumCount: albumsCount,
                artworkData: sList.compactMap({ $0.artworkData }).first
            )
        }.sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
        
        let gSet = Set(songs.compactMap { $0.genre?.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty })
        self.genres = Array(gSet).sorted()
        
        self.folders = Dictionary(grouping: songs, by: { $0.folderName })
    }
    
    public func toggleFavorite(for song: Song) {
        let currentFav = allSongs.first(where: { $0.id == song.id })?.isFavorite ?? (AudioPlayerManager.shared.currentSong?.id == song.id ? (AudioPlayerManager.shared.currentSong?.isFavorite ?? song.isFavorite) : song.isFavorite)
        let newFav = !currentFav
        DataStore.shared.setFavorite(songId: song.id, isFavorite: newFav)
        
        if let idx = allSongs.firstIndex(where: { $0.id == song.id }) {
            allSongs[idx].isFavorite = newFav
            LuneAiEngine.shared.onSongFavoriteToggled(allSongs[idx], isFavorite: newFav)
        }
        
        if AudioPlayerManager.shared.currentSong?.id == song.id {
            AudioPlayerManager.shared.currentSong?.isFavorite = newFav
        }
        
        for qIdx in AudioPlayerManager.shared.queue.indices {
            if AudioPlayerManager.shared.queue[qIdx].id == song.id {
                AudioPlayerManager.shared.queue[qIdx].isFavorite = newFav
            }
        }
    }
    
    public func updateLyrics(for songId: Int64, lyrics: String) {
        if let idx = allSongs.firstIndex(where: { $0.id == songId }) {
            allSongs[idx].lyrics = lyrics
        }
        if AudioPlayerManager.shared.currentSong?.id == songId {
            AudioPlayerManager.shared.currentSong?.lyrics = lyrics
        }
    }
    
    // MARK: - Song Deletion
    
    public func deleteSong(_ song: Song) {
        DataStore.shared.hideSong(id: song.id)
        
        if song.url.isFileURL {
            try? FileManager.default.removeItem(at: song.url)
        }
        
        ArtworkCache.shared.remove(for: song.id)
        
        DataStore.shared.removeSongFromAllPlaylists(songId: song.id)
        DataStore.shared.setFavorite(songId: song.id, isFavorite: false)
        
        let player = AudioPlayerManager.shared
        if player.currentSong?.id == song.id {
            if player.queue.count > 1 {
                player.next()
            } else {
                player.stop()
            }
        }
        
        player.queue.removeAll { $0.id == song.id }
        
        self.allSongs.removeAll { $0.id == song.id }
        self.recentlyAddedSongs.removeAll { $0.id == song.id }
        self.rebuildCollections(from: self.allSongs)
        
        LuneAiEngine.shared.refreshMixes(allSongs: self.allSongs)
    }
}

private struct AudioFile: Sendable {
    let url: URL
    let key: String
    let size: Int
    let modified: Date
    let created: Date
}

private struct CachedSong: Codable, Sendable {
    let key: String
    let isLocal: Bool
    let size: Int
    let modified: Date
    let song: Song
}
