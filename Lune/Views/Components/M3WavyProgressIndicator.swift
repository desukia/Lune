import SwiftUI

public struct M3WavyProgressIndicator: View {
    @Binding var progress: Double
    let isPlaying: Bool
    let isWavy: Bool
    let primaryColor: Color
    let trackColor: Color
    let onSeek: (Double) -> Void
    
    @State private var isDragging: Bool = false
    @State private var dragProgress: Double = 0.0
    
    private let waveLength: CGFloat = 36.0
    private let waveHeight: CGFloat = 6.0
    private var waveAmplitude: CGFloat { waveHeight / 2.0 }
    private let waveThickness: CGFloat = 4.0
    private let trackThickness: CGFloat = 4.0
    private let cycleDuration: Double = 2.0
    
    public init(
        progress: Binding<Double>,
        isPlaying: Bool,
        isWavy: Bool = true,
        primaryColor: Color = .white,
        trackColor: Color = Color.white.opacity(0.24),
        onSeek: @escaping (Double) -> Void
    ) {
        self._progress = progress
        self.isPlaying = isPlaying
        self.isWavy = isWavy
        self.primaryColor = primaryColor
        self.trackColor = trackColor
        self.onSeek = onSeek
    }
    
    public var body: some View {
        TimelineView(.animation(paused: !isPlaying || isDragging)) { timeline in
            let time = timeline.date.timeIntervalSinceReferenceDate
            let progressCycle = time.truncatingRemainder(dividingBy: cycleDuration) / cycleDuration
            let phase = isPlaying ? progressCycle * 2.0 * .pi : 0.0
            let thumbRotation = isPlaying ? progressCycle * 360.0 : 0.0
            
            GeometryReader { geometry in
                let width = geometry.size.width
                let height = geometry.size.height
                let centerY = height / 2.0
                let current = isDragging ? dragProgress : progress
                let activeWidth = max(0.0, min(width, width * CGFloat(current)))
                let effectiveAmplitude: CGFloat = (isPlaying && isWavy && !isDragging) ? waveAmplitude : 0.0
                
                ZStack(alignment: .leading) {
                    if activeWidth < width {
                        let unplayedWidth = max(0.0, width - activeWidth)
                        Capsule()
                            .fill(trackColor)
                            .frame(width: unplayedWidth, height: trackThickness)
                            .offset(x: activeWidth)
                    }
                    
                    if activeWidth > 0 {
                        if effectiveAmplitude > 0.05 && activeWidth > 12 {
                            M3WavySineShape(
                                phase: phase,
                                amplitude: effectiveAmplitude,
                                wavelength: waveLength,
                                endX: activeWidth,
                                centerY: centerY
                            )
                            .stroke(
                                primaryColor,
                                style: StrokeStyle(lineWidth: waveThickness, lineCap: .round, lineJoin: .round)
                            )
                        } else {
                            Capsule()
                                .fill(primaryColor)
                                .frame(width: max(activeWidth, waveThickness), height: waveThickness)
                        }
                    }
                    
                    RoundedRectangle(cornerRadius: 4.5, style: .continuous)
                        .fill(primaryColor)
                        .frame(width: 14, height: 14)
                        .rotationEffect(.degrees((isPlaying && !isDragging) ? thumbRotation : 0))
                        .shadow(color: Color.black.opacity(0.35), radius: 2, x: 0, y: 1)
                        .offset(x: activeWidth - 7)
                }
                .frame(width: width, height: height, alignment: .leading)
                .contentShape(Rectangle())
                .gesture(
                    DragGesture(minimumDistance: 0)
                        .onChanged { value in
                            if !isDragging {
                                isDragging = true
                                UIImpactFeedbackGenerator(style: .light).impactOccurred()
                            }
                            guard width > 0 else { return }
                            let clampedX = max(0.0, min(Double(width), Double(value.location.x)))
                            let newProgress = clampedX / Double(width)
                            dragProgress = newProgress
                            progress = newProgress
                        }
                        .onEnded { value in
                            guard width > 0 else { return }
                            let clampedX = max(0.0, min(Double(width), Double(value.location.x)))
                            let finalProgress = clampedX / Double(width)
                            isDragging = false
                            dragProgress = finalProgress
                            progress = finalProgress
                            onSeek(finalProgress)
                            UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                        }
                )
            }
        }
        .frame(height: 32)
    }
}

// MARK: - Mathematical Sine Wave Shape (Propagates towards TAIL)
private struct M3WavySineShape: Shape {
    var phase: Double
    var amplitude: CGFloat
    var wavelength: CGFloat
    var endX: CGFloat
    var centerY: CGFloat
    
    var animatableData: AnimatablePair<Double, CGFloat> {
        get { AnimatablePair(phase, amplitude) }
        set {
            phase = newValue.first
            amplitude = newValue.second
        }
    }
    
    func path(in rect: CGRect) -> Path {
        var path = Path()
        guard endX > 0 else { return path }
        
        path.move(to: CGPoint(x: 0, y: centerY))
        
        let step: CGFloat = 4.0
        var x: CGFloat = 0.0
        while x <= endX {
            let relativeX = x / wavelength
            let startTaper = max(0.0, min(1.0, x / 10.0))
            let endTaper = max(0.0, min(1.0, (endX - x) / 14.0))
            let currentAmp = amplitude * startTaper * endTaper
            let y = centerY + sin(relativeX * 2 * .pi + phase) * currentAmp
            path.addLine(to: CGPoint(x: x, y: y))
            x += step
        }
        
        path.addLine(to: CGPoint(x: endX, y: centerY))
        
        return path
    }
}
