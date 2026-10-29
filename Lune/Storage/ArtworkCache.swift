import UIKit

public final class ArtworkCache: @unchecked Sendable {
    public static let shared = ArtworkCache()
    
    private let cache = NSCache<NSString, UIImage>()
    
    private init() {
        cache.countLimit = 400
        cache.totalCostLimit = 100 * 1024 * 1024
    }
    
    public func image(for songId: Int64, data: Data?) -> UIImage? {
        image(for: "song_\(songId)", data: data)
    }
    
    public func image(for key: String, data: Data?) -> UIImage? {
        guard let data = data, !data.isEmpty else { return nil }
        let nsKey = NSString(string: key)
        if let cached = cache.object(forKey: nsKey) {
            return cached
        }
        if let decoded = UIImage(data: data) {
            cache.setObject(decoded, forKey: nsKey, cost: data.count)
            return decoded
        }
        return nil
    }
    
    public func get(key: String) -> UIImage? {
        cache.object(forKey: NSString(string: key))
    }
    
    public func set(image: UIImage, for key: String) {
        cache.setObject(image, forKey: NSString(string: key))
    }
    
    public func remove(for songId: Int64) {
        cache.removeObject(forKey: NSString(string: "song_\(songId)"))
    }
    
    public func clear() {
        cache.removeAllObjects()
    }
}
