import SwiftUI

@MainActor
public struct AiMixDetailView: View {
    let mix: AiMix
    @ObservedObject var player: AudioPlayerManager
    let primaryColor: Color
    @Environment(\.dismiss) private var dismiss
    
    @MainActor
    public init(mix: AiMix, player: AudioPlayerManager, primaryColor: Color = Color(hex: 0xD0BCFF)) {
        self.mix = mix
        self.player = player
        self.primaryColor = primaryColor
    }
    
    @MainActor
    public init(mix: AiMix, primaryColor: Color = Color(hex: 0xD0BCFF)) {
        self.mix = mix
        self.player = .shared
        self.primaryColor = primaryColor
    }
    
    public var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 20) {
                    ZStack {
                        LinearGradient(
                            colors: mix.gradientColors,
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                        
                        VStack(spacing: 12) {
                            if !mix.songs.isEmpty {
                                HStack(spacing: -14) {
                                    ForEach(Array(mix.songs.prefix(4).enumerated()), id: \.element.id) { index, song in
                                        Group {
                                            if let img = ArtworkCache.shared.image(for: song.id, data: song.artworkData) {
                                                Image(uiImage: img)
                                                    .resizable()
                                                    .aspectRatio(contentMode: .fill)
                                                    .frame(width: 56, height: 56)
                                                    .clipShape(Circle())
                                            } else {
                                                Circle()
                                                    .fill(Color.white.opacity(0.22))
                                                    .frame(width: 56, height: 56)
                                                    .overlay(
                                                        Image(systemName: mix.iconName)
                                                            .font(.system(size: 18, weight: .bold))
                                                            .foregroundColor(.white)
                                                    )
                                            }
                                        }
                                        .overlay(Circle().stroke(Color.white.opacity(0.8), lineWidth: 2))
                                        .zIndex(Double(4 - index))
                                    }
                                }
                                .padding(.bottom, 4)
                            } else {
                                Image(systemName: mix.iconName)
                                    .font(.system(size: 44, weight: .bold))
                                    .foregroundColor(.white)
                            }
                            
                            Text(mix.title.localized)
                                .font(.custom("Quicksand-Bold", size: 24))
                                .foregroundColor(.white)
                            
                            Text(mix.description.localized)
                                .font(.custom("Quicksand-Regular", size: 14))
                                .foregroundColor(.white.opacity(0.88))
                                .multilineTextAlignment(.center)
                                .padding(.horizontal, 24)
                            
                            HStack(spacing: 14) {
                                Button {
                                    UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                                    player.playQueue(mix.songs)
                                    dismiss()
                                } label: {
                                    HStack(spacing: 6) {
                                        Image(systemName: "play.fill")
                                        Text("Play All".localized)
                                            .font(.custom("Quicksand-Bold", size: 14))
                                    }
                                    .foregroundColor(.black)
                                    .padding(.horizontal, 22)
                                    .padding(.vertical, 12)
                                    .background(Capsule().fill(Color.white))
                                    .shadow(color: Color.black.opacity(0.20), radius: 6, x: 0, y: 3)
                                }
                                .buttonStyle(M3BounceButtonStyle())
                                
                                Button {
                                    UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                                    let shuffled = LuneAiEngine.shared.generateSmartShuffle(mix.songs)
                                    player.playQueue(shuffled)
                                    dismiss()
                                } label: {
                                    HStack(spacing: 6) {
                                        Image(systemName: "shuffle")
                                        Text("Smart Shuffle".localized)
                                            .font(.custom("Quicksand-Bold", size: 14))
                                    }
                                    .foregroundColor(.white)
                                    .padding(.horizontal, 22)
                                    .padding(.vertical, 12)
                                    .background(Capsule().fill(Color.white.opacity(0.24)))
                                    .overlay(Capsule().stroke(Color.white.opacity(0.45), lineWidth: 1))
                                }
                                .buttonStyle(M3BounceButtonStyle())
                            }
                            .padding(.top, 8)
                        }
                        .padding(.vertical, 28)
                    }
                    .clipShape(RoundedRectangle(cornerRadius: 26, style: .continuous))
                    .shadow(color: (mix.gradientColors.first ?? Color.black).opacity(0.25), radius: 12, x: 0, y: 6)
                    .padding(.horizontal, 16)
                    
                    LazyVStack(spacing: 0) {
                        ForEach(Array(mix.songs.enumerated()), id: \.element.id) { index, song in
                            Button {
                                UIImpactFeedbackGenerator(style: .light).impactOccurred()
                                player.playQueue(mix.songs, startingAt: index)
                                dismiss()
                            } label: {
                                HStack(spacing: 12) {
                                    Text("\(index + 1)")
                                        .font(.custom("Quicksand-Bold", size: 13))
                                        .foregroundColor(.secondary)
                                        .frame(width: 22)
                                    
                                    if let img = ArtworkCache.shared.image(for: song.id, data: song.artworkData) {
                                        Image(uiImage: img)
                                            .resizable()
                                            .aspectRatio(contentMode: .fill)
                                            .frame(width: 44, height: 44)
                                            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                                    } else {
                                        ArtworkPlaceholderView(size: 44, cornerRadius: 10)
                                    }
                                    
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(song.title)
                                            .font(.custom("Quicksand-Bold", size: 15))
                                            .foregroundColor(.primary)
                                            .lineLimit(1)
                                        Text(song.artist)
                                            .font(.custom("Quicksand-Regular", size: 13))
                                            .foregroundColor(.secondary)
                                            .lineLimit(1)
                                    }
                                    Spacer()
                                    Text(song.formattedDuration)
                                        .font(.custom("Quicksand-Regular", size: 12))
                                        .foregroundColor(.secondary)
                                }
                                .padding(10)
                                .groupedGlassRow(RowPosition(index: index, count: mix.songs.count))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.horizontal, 16)
                }
                .padding(.top, 16)
                .padding(.bottom, 40)
            }
            .navigationTitle(mix.title.localized)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Close".localized) { dismiss() }
                        .font(.custom("Quicksand-Bold", size: 15))
                }
            }
        }
        .appBlurBackground()
    }
}
