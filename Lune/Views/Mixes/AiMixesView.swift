import SwiftUI

@MainActor
public struct AiMixesView: View {
    @ObservedObject var aiEngine: LuneAiEngine
    @ObservedObject var library: MusicLibraryManager
    @ObservedObject var player: AudioPlayerManager
    @ObservedObject var settings: SettingsManager
    @Environment(\.colorScheme) private var colorScheme
    
    @State private var selectedMix: AiMix? = nil
    
    @MainActor
    public init(
        aiEngine: LuneAiEngine,
        library: MusicLibraryManager,
        player: AudioPlayerManager,
        settings: SettingsManager
    ) {
        self.aiEngine = aiEngine
        self.library = library
        self.player = player
        self.settings = settings
    }
    
    @MainActor
    public init() {
        self.aiEngine = .shared
        self.library = .shared
        self.player = .shared
        self.settings = .shared
    }
    
    public var body: some View {
        let colors = settings.resolveColors(for: colorScheme)
        
        ScrollView(.vertical, showsIndicators: false) {
            VStack(spacing: 20) {
                expressiveCollageBanner(colors: colors)
                
                quickActionCards(colors: colors)
                
                VStack(alignment: .leading, spacing: 14) {
                    Text("Your Personalized Mixes".localized)
                        .font(.custom("Quicksand-Bold", size: 22))
                        .foregroundColor(colors.onSurface)
                        .padding(.horizontal, 20)
                    
                    if aiEngine.aiMixes.isEmpty {
                        emptyMixesHint(colors: colors)
                    } else {
                        LazyVStack(spacing: 16) {
                            ForEach(aiEngine.aiMixes) { mix in
                                mixCard(mix, colors: colors)
                            }
                        }
                        .padding(.horizontal, 16)
                    }
                }
            }
            .padding(.top, 12)
            .padding(.bottom, 220)
        }
        .sheet(item: $selectedMix) { mix in
            AiMixDetailView(mix: mix, player: player, primaryColor: colors.primary)
        }
    }
    
    // MARK: - 1. M3 Expressive Collage Header Banner
    
    private func expressiveCollageBanner(colors: LuneColorScheme) -> some View {
        let bannerShape = UnevenRoundedRectangle(
            topLeadingRadius: 32,
            bottomLeadingRadius: 16,
            bottomTrailingRadius: 32,
            topTrailingRadius: 16,
            style: .continuous
        )
        let topSongs = Array(library.allSongs.prefix(3))
        let analyzedPercent = library.allSongs.isEmpty ? 0.40 : 0.92
        
        return VStack(alignment: .leading, spacing: 16) {
            HStack(alignment: .center, spacing: 12) {
                VStack(alignment: .leading, spacing: 6) {
                    HStack(spacing: 5) {
                        Image(systemName: "sparkles")
                            .font(.system(size: 11, weight: .bold))
                        Text("ai_core_title".localized.uppercased())
                            .font(.custom("Quicksand-Bold", size: 10))
                            .tracking(0.8)
                    }
                    .foregroundColor(colors.primary)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(Capsule().fill(colors.primary.opacity(0.14)))
                    
                    Text("ai_musical_intelligence".localized)
                        .font(.custom("Quicksand-Bold", size: 21))
                        .foregroundColor(colors.onSurface)
                        .lineLimit(1)
                    
                    Text("ai_local_learning_desc".localized)
                        .font(.custom("Quicksand-Regular", size: 12))
                        .foregroundColor(colors.onSurfaceVariant)
                        .fixedSize(horizontal: false, vertical: true)
                }
                
                Spacer(minLength: 4)
                
                ZStack {
                    if topSongs.count >= 3 {
                        collageTile(song: topSongs[2], size: 48, cornerRadius: 14, colors: colors)
                            .rotationEffect(.degrees(10))
                            .offset(x: 24, y: -4)
                    }
                    if topSongs.count >= 2 {
                        collageTile(song: topSongs[1], size: 52, cornerRadius: 15, colors: colors)
                            .rotationEffect(.degrees(-8))
                            .offset(x: -22, y: 4)
                    }
                    if let first = topSongs.first {
                        collageTile(song: first, size: 58, cornerRadius: 18, colors: colors, borderWidth: 2)
                            .shadow(color: Color.black.opacity(0.28), radius: 8, x: 0, y: 4)
                    } else {
                        RoundedRectangle(cornerRadius: 18, style: .continuous)
                            .fill(colors.primary.opacity(0.18))
                            .frame(width: 56, height: 56)
                            .overlay(
                                Image(systemName: "music.note")
                                    .font(.system(size: 22, weight: .bold))
                                    .foregroundColor(colors.primary)
                            )
                    }
                }
                .frame(width: 106, height: 74)
            }
            
            VStack(spacing: 6) {
                HStack {
                    Text("ai_affinity_flow".localized)
                        .font(.custom("Quicksand-Medium", size: 11.5))
                        .foregroundColor(colors.onSurfaceVariant)
                    
                    Spacer()
                    
                    Text("%d songs".localized(library.allSongs.count))
                        .font(.custom("Quicksand-Bold", size: 11.5))
                        .foregroundColor(colors.primary)
                }
                
                M3WavyProgressIndicator(
                    progress: .constant(analyzedPercent),
                    isPlaying: true,
                    isWavy: true,
                    primaryColor: colors.primary,
                    trackColor: colors.outlineVariant.opacity(0.28)
                ) { _ in }
                .allowsHitTesting(false)
            }
            
            Button {
                UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                guard !library.allSongs.isEmpty else { return }
                let shuffled = aiEngine.generateSmartShuffle(library.allSongs, startingSong: player.currentSong)
                player.playQueue(shuffled)
            } label: {
                HStack(spacing: 8) {
                    Image(systemName: "shuffle")
                        .font(.system(size: 15, weight: .bold))
                    Text("ai_start_smart_shuffle".localized)
                        .font(.custom("Quicksand-Bold", size: 14))
                }
                .foregroundColor(colors.onPrimary)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 13)
                .background(
                    RoundedRectangle(cornerRadius: 18, style: .continuous)
                        .fill(colors.primary)
                )
            }
            .buttonStyle(M3BounceButtonStyle(scale: 0.97))
        }
        .padding(20)
        .background(
            bannerShape
                .fill(colors.surfaceContainerHigh.opacity(0.85))
                .overlay(
                    bannerShape
                        .stroke(colors.outlineVariant.opacity(0.30), lineWidth: 1)
                )
        )
        .shadow(color: Color.black.opacity(colors.isDark ? 0.28 : 0.08), radius: 12, x: 0, y: 6)
        .padding(.horizontal, 16)
    }
    
    private func collageTile(
        song: Song,
        size: CGFloat,
        cornerRadius: CGFloat,
        colors: LuneColorScheme,
        borderWidth: CGFloat = 1.5
    ) -> some View {
        Group {
            if let img = ArtworkCache.shared.image(for: song.id, data: song.artworkData) {
                Image(uiImage: img)
                    .resizable()
                    .aspectRatio(contentMode: .fill)
                    .frame(width: size, height: size)
                    .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
            } else {
                ArtworkPlaceholderView(size: size, cornerRadius: cornerRadius)
            }
        }
        .overlay(
            RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                .stroke(colors.surface, lineWidth: borderWidth)
        )
        .shadow(color: Color.black.opacity(0.20), radius: 4, x: 0, y: 2)
    }
    
    // MARK: - 2. Quick Action Feature Cards
    
    private func quickActionCards(colors: LuneColorScheme) -> some View {
        HStack(spacing: 12) {
            actionCard(
                title: "ai_discovery_title".localized,
                subtitle: "ai_discovery_desc".localized,
                icon: "safari.fill",
                accent: Color(hex: 0x10B981),
                colors: colors
            ) {
                guard !library.allSongs.isEmpty else { return }
                let discovery = aiEngine.generateDiscoveryQueue(library.allSongs, seedSong: player.currentSong)
                player.playQueue(discovery)
            }
            
            actionCard(
                title: "ai_smart_radio_title".localized,
                subtitle: "ai_smart_radio_desc".localized,
                icon: "wand.and.stars",
                accent: Color(hex: 0xEC4899),
                colors: colors
            ) {
                guard !library.allSongs.isEmpty else { return }
                let seed = player.currentSong
                    ?? library.allSongs.max(by: { aiEngine.getSongAffinity(songId: $0.id) < aiEngine.getSongAffinity(songId: $1.id) })
                    ?? library.allSongs.first
                if let seed = seed {
                    let smartQueue = aiEngine.generateSmartShuffle(library.allSongs, startingSong: seed)
                    player.playQueue(smartQueue)
                }
            }
        }
        .padding(.horizontal, 16)
    }
    
    private func actionCard(
        title: String,
        subtitle: String,
        icon: String,
        accent: Color,
        colors: LuneColorScheme,
        action: @escaping () -> Void
    ) -> some View {
        Button {
            UIImpactFeedbackGenerator(style: .medium).impactOccurred()
            action()
        } label: {
            VStack(alignment: .leading, spacing: 0) {
                ZStack {
                    Circle()
                        .fill(accent.opacity(0.22))
                        .frame(width: 38, height: 38)
                    Image(systemName: icon)
                        .font(.system(size: 17, weight: .bold))
                        .foregroundColor(accent)
                }
                
                Spacer(minLength: 12)
                
                Text(title)
                    .font(.custom("Quicksand-Bold", size: 15))
                    .foregroundColor(colors.onSurface)
                    .lineLimit(1)
                
                Text(subtitle)
                    .font(.custom("Quicksand-Regular", size: 11.5))
                    .foregroundColor(colors.onSurfaceVariant)
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .frame(height: 92)
            .padding(16)
            .background(
                RoundedRectangle(cornerRadius: 24, style: .continuous)
                    .fill(colors.surfaceContainerHigh.opacity(0.85))
                    .overlay(
                        RoundedRectangle(cornerRadius: 24, style: .continuous)
                            .stroke(colors.outlineVariant.opacity(0.25), lineWidth: 1)
                    )
            )
        }
        .buttonStyle(M3BounceButtonStyle(scale: 0.96))
    }
    
    // MARK: - 3. Personalized AI Mix Card
    
    private func mixCard(_ mix: AiMix, colors: LuneColorScheme) -> some View {
        Button {
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
            selectedMix = mix
        } label: {
            VStack(alignment: .leading, spacing: 0) {
                ZStack {
                    LinearGradient(
                        colors: mix.gradientColors,
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                    
                    LinearGradient(
                        colors: [Color.white.opacity(0.22), Color.clear],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                    
                    HStack(spacing: 0) {
                        HStack(spacing: -14) {
                            ForEach(Array(mix.songs.prefix(4).enumerated()), id: \.element.id) { index, song in
                                Group {
                                    if let img = ArtworkCache.shared.image(for: song.id, data: song.artworkData) {
                                        Image(uiImage: img)
                                            .resizable()
                                            .aspectRatio(contentMode: .fill)
                                            .frame(width: 64, height: 64)
                                            .clipShape(Circle())
                                    } else {
                                        Circle()
                                            .fill(Color.white.opacity(0.22))
                                            .frame(width: 64, height: 64)
                                            .overlay(
                                                Image(systemName: mix.iconName)
                                                    .font(.system(size: 20, weight: .bold))
                                                    .foregroundColor(.white)
                                            )
                                    }
                                }
                                .overlay(Circle().stroke(Color.white.opacity(0.75), lineWidth: 2))
                                .shadow(color: Color.black.opacity(0.25), radius: 5, x: 0, y: 3)
                                .zIndex(Double(4 - index))
                            }
                        }
                        
                        Spacer(minLength: 12)
                        
                        Button {
                            UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                            player.playQueue(mix.songs)
                        } label: {
                            Circle()
                                .fill(Color.white)
                                .frame(width: 52, height: 52)
                                .overlay(
                                    Image(systemName: "play.fill")
                                        .font(.system(size: 20, weight: .bold))
                                        .foregroundColor(.black)
                                        .offset(x: 1.5)
                                )
                                .shadow(color: Color.black.opacity(0.28), radius: 8, x: 0, y: 4)
                        }
                        .buttonStyle(M3BounceButtonStyle(scale: 0.90))
                    }
                    .padding(.horizontal, 18)
                }
                .frame(height: 118)
                
                VStack(alignment: .leading, spacing: 6) {
                    HStack(alignment: .center) {
                        HStack(spacing: 8) {
                            Image(systemName: mix.iconName)
                                .font(.system(size: 16, weight: .bold))
                                .foregroundColor(mix.gradientColors.first ?? colors.primary)
                            
                            Text(mix.title.localized)
                                .font(.custom("Quicksand-Bold", size: 19))
                                .foregroundColor(colors.onSurface)
                                .lineLimit(1)
                        }
                        
                        Spacer(minLength: 8)
                        
                        Text("%d songs".localized(mix.songs.count))
                            .font(.custom("Quicksand-Bold", size: 11))
                            .foregroundColor(colors.primary)
                            .padding(.horizontal, 9)
                            .padding(.vertical, 4)
                            .background(
                                RoundedRectangle(cornerRadius: 10, style: .continuous)
                                    .fill(colors.primary.opacity(0.12))
                            )
                    }
                    
                    Text(mix.subtitle.localized)
                        .font(.custom("Quicksand-Regular", size: 13))
                        .foregroundColor(colors.onSurfaceVariant)
                        .lineLimit(2)
                    
                    if !mix.songs.isEmpty {
                        VStack(alignment: .leading, spacing: 4) {
                            ForEach(mix.songs.prefix(3)) { song in
                                HStack(spacing: 8) {
                                    Image(systemName: "music.note")
                                        .font(.system(size: 11, weight: .semibold))
                                        .foregroundColor(colors.primary.opacity(0.65))
                                    
                                    Text("\(song.title) • \(song.artist)")
                                        .font(.custom("Quicksand-Medium", size: 12))
                                        .foregroundColor(colors.onSurface.opacity(0.85))
                                        .lineLimit(1)
                                }
                            }
                        }
                        .padding(.top, 6)
                    }
                }
                .padding(18)
            }
            .background(colors.surfaceContainerHigh.opacity(0.88))
            .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 24, style: .continuous)
                    .stroke(colors.outlineVariant.opacity(0.28), lineWidth: 1)
            )
            .shadow(color: (mix.gradientColors.first ?? Color.black).opacity(0.18), radius: 10, x: 0, y: 5)
        }
        .buttonStyle(M3BounceButtonStyle(scale: 0.98))
    }
    
    private func emptyMixesHint(colors: LuneColorScheme) -> some View {
        VStack(spacing: 8) {
            Image(systemName: "music.note")
                .font(.system(size: 32))
                .foregroundColor(colors.onSurfaceVariant)
            Text("Analyzing your library...".localized)
                .font(.custom("Quicksand-Bold", size: 15))
                .foregroundColor(colors.onSurfaceVariant)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 40)
    }
}
