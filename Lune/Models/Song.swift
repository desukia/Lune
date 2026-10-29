import Foundation

public struct Song: Identifiable, Hashable, Codable, Sendable {
    public let id: Int64
    public let albumId: Int64
    public var title: String
    public var artist: String
    public var album: String
    public let duration: TimeInterval
    public let url: URL
    public let path: String
    public let dateAdded: Date
    public var artworkData: Data?
    public var artworkURL: URL?
    public var genre: String?
    public let folderName: String
    public var isHiFi: Bool
    public var isFavorite: Bool
    public var lyrics: String?
    public let format: String
    public let bitrate: Int?
    public let trackNumber: Int
    public var isHiRes: Bool
    public let sampleRate: Int?
    public let bitDepth: Int?
    
    public init(
        id: Int64 = 0,
        albumId: Int64 = 0,
        title: String,
        artist: String,
        album: String,
        duration: TimeInterval,
        url: URL,
        path: String = "",
        dateAdded: Date = Date(),
        artworkData: Data? = nil,
        artworkURL: URL? = nil,
        genre: String? = nil,
        folderName: String = "Music",
        isHiFi: Bool = false,
        isFavorite: Bool = false,
        lyrics: String? = nil,
        format: String = "MP3",
        bitrate: Int? = nil,
        trackNumber: Int = 0,
        isHiRes: Bool = false,
        sampleRate: Int? = nil,
        bitDepth: Int? = nil
    ) {
        self.id = (id != 0) ? id : LuneIdGenerator.songId(url: url, title: title, artist: artist)
        self.albumId = (albumId != 0) ? albumId : LuneIdGenerator.albumId(album: album, artist: artist)
        self.title = title
        self.artist = artist
        self.album = album
        self.duration = duration
        self.url = url
        self.path = path.isEmpty ? url.path : path
        self.dateAdded = dateAdded
        self.artworkData = artworkData
        self.artworkURL = artworkURL
        self.genre = genre
        self.folderName = folderName
        self.isHiFi = isHiFi
        self.isFavorite = isFavorite
        self.lyrics = lyrics
        self.format = format
        self.bitrate = bitrate
        self.trackNumber = trackNumber
        self.isHiRes = isHiRes
        self.sampleRate = sampleRate
        self.bitDepth = bitDepth
    }
    
    public var formattedDuration: String {
        let minutes = Int(duration) / 60
        let seconds = Int(duration) % 60
        return String(format: "%d:%02d", minutes, seconds)
    }
    
    // O caminho do app muda a cada atualização, então o cache remonta a URL
    func relocated(to newURL: URL) -> Song {
        Song(
            id: id, albumId: albumId, title: title, artist: artist, album: album,
            duration: duration, url: newURL, dateAdded: dateAdded,
            artworkData: artworkData, artworkURL: artworkURL, genre: genre,
            folderName: folderName, isHiFi: isHiFi, isFavorite: isFavorite, lyrics: lyrics,
            format: format, bitrate: bitrate, trackNumber: trackNumber,
            isHiRes: isHiRes, sampleRate: sampleRate, bitDepth: bitDepth
        )
    }
}
