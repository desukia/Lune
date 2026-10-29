import SwiftUI

public enum RowPosition {
    case first
    case middle
    case last
    case single
    
    public init(index: Int, count: Int) {
        if count <= 1 { self = .single }
        else if index == 0 { self = .first }
        else if index == count - 1 { self = .last }
        else { self = .middle }
    }
    
    public func shape(radius: CGFloat) -> GroupedCardShape {
        let top: CGFloat = (self == .first || self == .single) ? radius : 0
        let bottom: CGFloat = (self == .last || self == .single) ? radius : 0
        return GroupedCardShape(topLeading: top, bottomLeading: bottom, bottomTrailing: bottom, topTrailing: top)
    }
    
    var hasDivider: Bool { self == .first || self == .middle }
}

public extension View {
    func rowDivider(_ position: RowPosition) -> some View {
        overlay(alignment: .bottom) {
            if position.hasDivider {
                Rectangle()
                    .fill(Color.primary.opacity(0.08))
                    .frame(height: 0.5)
                    .padding(.horizontal, 14)
            }
        }
    }
    
    func groupedGlassRow(_ position: RowPosition, variant: LiquidGlassVariant = .regular, radius: CGFloat = 16) -> some View {
        liquidGlass(variant, in: position.shape(radius: radius), hasBorder: position == .single, shadowRadius: 0)
            .rowDivider(position)
    }
}

public struct GroupedCardShape: Shape {
    var topLeading: CGFloat
    var bottomLeading: CGFloat
    var bottomTrailing: CGFloat
    var topTrailing: CGFloat
    
    public init(topLeading: CGFloat, bottomLeading: CGFloat, bottomTrailing: CGFloat, topTrailing: CGFloat) {
        self.topLeading = topLeading
        self.bottomLeading = bottomLeading
        self.bottomTrailing = bottomTrailing
        self.topTrailing = topTrailing
    }
    
    public func path(in rect: CGRect) -> Path {
        var path = Path()
        let tl = min(topLeading, min(rect.width / 2, rect.height / 2))
        let tr = min(topTrailing, min(rect.width / 2, rect.height / 2))
        let bl = min(bottomLeading, min(rect.width / 2, rect.height / 2))
        let br = min(bottomTrailing, min(rect.width / 2, rect.height / 2))
        
        path.move(to: CGPoint(x: rect.minX + tl, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.maxX - tr, y: rect.minY))
        path.addArc(center: CGPoint(x: rect.maxX - tr, y: rect.minY + tr), radius: tr, startAngle: .degrees(-90), endAngle: .degrees(0), clockwise: false)
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY - br))
        path.addArc(center: CGPoint(x: rect.maxX - br, y: rect.maxY - br), radius: br, startAngle: .degrees(0), endAngle: .degrees(90), clockwise: false)
        path.addLine(to: CGPoint(x: rect.minX + bl, y: rect.maxY))
        path.addArc(center: CGPoint(x: rect.minX + bl, y: rect.maxY - bl), radius: bl, startAngle: .degrees(90), endAngle: .degrees(180), clockwise: false)
        path.addLine(to: CGPoint(x: rect.minX, y: rect.minY + tl))
        path.addArc(center: CGPoint(x: rect.minX + tl, y: rect.minY + tl), radius: tl, startAngle: .degrees(180), endAngle: .degrees(270), clockwise: false)
        path.closeSubpath()
        return path
    }
}

@MainActor
public struct SongRowView: View {
    let song: Song
    let isCurrentSong: Bool
    let isPlaying: Bool
    let position: RowPosition
    let primaryColor: Color
    let onPlay: () -> Void
    let onToggleFavorite: () -> Void
    let onAddToPlaylist: () -> Void
    let onRemoveFromPlaylist: (() -> Void)?
    let onDelete: (() -> Void)?
    
    @ObservedObject private var settings: SettingsManager
    @Environment(\.colorScheme) private var colorScheme
    
    public init(
        song: Song,
        isCurrentSong: Bool = false,
        isPlaying: Bool = false,
        position: RowPosition = .single,
        primaryColor: Color = Color(hex: 0xD0BCFF),
        onPlay: @escaping () -> Void,
        onToggleFavorite: @escaping () -> Void = {},
        onAddToPlaylist: @escaping () -> Void = {},
        onRemoveFromPlaylist: (() -> Void)? = nil,
        onDelete: (() -> Void)? = nil
    ) {
        self.song = song
        self.isCurrentSong = isCurrentSong
        self.isPlaying = isPlaying
        self.position = position
        self.primaryColor = primaryColor
        self.onPlay = onPlay
        self.onToggleFavorite = onToggleFavorite
        self.onAddToPlaylist = onAddToPlaylist
        self.onRemoveFromPlaylist = onRemoveFromPlaylist
        self.onDelete = onDelete
        self.settings = .shared
    }
    
    public var body: some View {
        let colors = settings.resolveColors(for: colorScheme)
        let isM3 = settings.uiStyle == .materialYou
        
        Button {
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
            onPlay()
        } label: {
            HStack(spacing: 12) {
                ZStack {
                    if let img = ArtworkCache.shared.image(for: song.id, data: song.artworkData) {
                        Image(uiImage: img)
                            .resizable()
                            .aspectRatio(contentMode: .fill)
                            .frame(width: 48, height: 48)
                            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                    } else {
                        ArtworkPlaceholderView(size: 48, cornerRadius: 12)
                    }
                    
                    if isCurrentSong && isPlaying {
                        Circle()
                            .fill(colors.primary.opacity(0.85))
                            .frame(width: 24, height: 24)
                            .overlay(Image(systemName: "waveform").font(.system(size: 11, weight: .bold)).foregroundColor(.white))
                    }
                }
                
                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 6) {
                        Text(song.title)
                            .font(.custom("Quicksand-Bold", size: 15))
                            .foregroundColor(isCurrentSong ? colors.primary : (isM3 ? colors.onSurface : .primary))
                            .lineLimit(1)
                        
                        if song.isHiFi {
                            HiFiBadge(isHiRes: song.isHiRes)
                        }
                    }
                    
                    Text("\(song.formattedDuration) • \(song.artist)")
                        .font(.custom("Quicksand-Regular", size: 12))
                        .foregroundColor(isM3 ? colors.onSurfaceVariant : .secondary)
                        .lineLimit(1)
                    
                    if isM3 {
                        let bitrateText = song.isHiFi ? "FLAC | 1000kbps" : "MP3 | 320kbps"
                        Text(bitrateText)
                            .font(.system(size: 10, weight: .medium))
                            .foregroundColor(colors.onSurfaceVariant.opacity(0.60))
                            .lineLimit(1)
                    }
                }
                
                Spacer()
                
                HStack(spacing: 6) {
                    Button {
                        UIImpactFeedbackGenerator(style: .light).impactOccurred()
                        onToggleFavorite()
                    } label: {
                        Image(systemName: song.isFavorite ? "heart.fill" : "heart")
                            .font(.system(size: 16))
                            .foregroundColor(song.isFavorite ? Color(hex: 0xEF4444) : (isM3 ? colors.onSurfaceVariant.opacity(0.40) : Color.secondary.opacity(0.35)))
                            .padding(6)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    
                    Menu {
                        Button {
                            onPlay()
                        } label: {
                            Label("Play Now".localized, systemImage: "play.fill")
                        }
                        
                        Button {
                            AudioPlayerManager.shared.queue.insert(song, at: AudioPlayerManager.shared.currentIndex + 1)
                        } label: {
                            Label("Play Next".localized, systemImage: "text.line.first.and.arrowtriangle.forward")
                        }
                        
                        Button {
                            onToggleFavorite()
                        } label: {
                            Label(song.isFavorite ? "Remove from Favorites".localized : "Add to Favorites".localized, systemImage: song.isFavorite ? "heart.slash" : "heart")
                        }
                        
                        Button {
                            onAddToPlaylist()
                        } label: {
                            Label("Add to Playlist".localized, systemImage: "plus.circle")
                        }
                        
                        if let onRemoveFromPlaylist = onRemoveFromPlaylist {
                            Button(role: .destructive) {
                                onRemoveFromPlaylist()
                            } label: {
                                Label("Remove from Playlist".localized, systemImage: "minus.circle")
                            }
                        }
                        
                        if let onDelete = onDelete {
                            Divider()
                            Button(role: .destructive) {
                                onDelete()
                            } label: {
                                Label("Delete from device".localized, systemImage: "trash")
                            }
                        }
                    } label: {
                        Image(systemName: "ellipsis")
                            .font(.system(size: 14, weight: .bold))
                            .foregroundColor(isM3 ? colors.onSurfaceVariant.opacity(0.70) : .secondary)
                            .frame(width: 30, height: 30)
                            .background(
                                RoundedRectangle(cornerRadius: 8, style: .continuous)
                                    .fill(isM3 ? colors.primary.opacity(0.08) : Color.clear)
                            )
                    }
                }
            }
            .contentShape(Rectangle())
            .padding(.horizontal, 14)
            .padding(.vertical, isM3 ? 8 : 10)
            .background {
                if isM3 {
                    position.shape(radius: 28)
                        .fill(isCurrentSong ? colors.primaryContainer.opacity(0.70) : colors.secondaryContainer.opacity(0.40))
                } else {
                    Color.clear
                        .liquidGlass(
                            .regular,
                            in: position.shape(radius: 16),
                            interactive: false,
                            hasBorder: position == .single,
                            shadowRadius: 0
                        )
                }
            }
            .rowDivider(position)
        }
        .buttonStyle(M3BounceButtonStyle(scale: 0.98))
        .contextMenu {
            Button {
                onPlay()
            } label: {
                Label("Play Now".localized, systemImage: "play.fill")
            }
            
            Button {
                AudioPlayerManager.shared.queue.insert(song, at: AudioPlayerManager.shared.currentIndex + 1)
            } label: {
                Label("Play Next".localized, systemImage: "text.line.first.and.arrowtriangle.forward")
            }
            
            Button {
                onToggleFavorite()
            } label: {
                Label(song.isFavorite ? "Remove from Favorites".localized : "Add to Favorites".localized, systemImage: song.isFavorite ? "heart.slash" : "heart")
            }
            
            Button {
                onAddToPlaylist()
            } label: {
                Label("Add to Playlist".localized, systemImage: "plus.circle")
            }
            
            if let onRemoveFromPlaylist = onRemoveFromPlaylist {
                Button(role: .destructive) {
                    onRemoveFromPlaylist()
                } label: {
                    Label("Remove from Playlist".localized, systemImage: "minus.circle")
                }
            }
            
            if let onDelete = onDelete {
                Divider()
                Button(role: .destructive) {
                    onDelete()
                } label: {
                    Label("Delete from device".localized, systemImage: "trash")
                }
            }
        }
    }
}
