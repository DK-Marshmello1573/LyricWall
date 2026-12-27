import SwiftUI

// MARK: - Live OS Adaptive Glass Style

struct LiveOSStyle {
    let isDark: Bool
    let accent: Color
    let primaryText: Color
    let secondaryText: Color
    let cardFill: Color
    let cardBorder: Color
    let trackFill: Color

    static func from(palette: ArtworkPalette) -> LiveOSStyle {
        let lum = 0.2126 * palette.mid.r + 0.7152 * palette.mid.g + 0.0722 * palette.mid.b
        // Prefer rich dark glass for most album covers; lift subtly for luminous covers
        let isDark = lum < 0.34
        let accent = liftedAccent(from: palette.accent, isDark: isDark)

        if isDark {
            return LiveOSStyle(
                isDark: true,
                accent: accent,
                primaryText: .white.opacity(0.96),
                secondaryText: .white.opacity(0.58),
                cardFill: Color.white.opacity(0.085),
                cardBorder: Color.white.opacity(0.14),
                trackFill: Color.white.opacity(0.18)
            )
        } else {
            return LiveOSStyle(
                isDark: false,
                accent: accent,
                primaryText: Color(red: 0.08, green: 0.08, blue: 0.12).opacity(0.94),
                secondaryText: Color(red: 0.15, green: 0.15, blue: 0.22).opacity(0.58),
                cardFill: Color.white.opacity(0.56),
                cardBorder: Color.white.opacity(0.72),
                trackFill: Color.black.opacity(0.14)
            )
        }
    }

    private static func liftedAccent(from rgb: RGBColor, isDark: Bool) -> Color {
        let maxC = max(rgb.r, max(rgb.g, rgb.b))
        let r = maxC > 0.01 ? rgb.r / maxC : 0.4
        let g = maxC > 0.01 ? rgb.g / maxC : 0.7
        let b = maxC > 0.01 ? rgb.b / maxC : 1.0
        if isDark {
            return Color(
                red: min(1.0, r * 0.76 + 0.24),
                green: min(1.0, g * 0.76 + 0.24),
                blue: min(1.0, b * 0.76 + 0.24)
            )
        } else {
            return Color(red: r * 0.85, green: g * 0.85, blue: b * 0.85)
        }
    }
}

extension Color {
    init(hex: UInt32, opacity: Double = 1.0) {
        let r = Double((hex >> 16) & 0xFF) / 255.0
        let g = Double((hex >> 8) & 0xFF) / 255.0
        let b = Double(hex & 0xFF) / 255.0
        self.init(.sRGB, red: r, green: g, blue: b, opacity: opacity)
    }
}

// MARK: - Shared Frosted Card Container

struct FrostedGlassCard<Content: View>: View {
    let style: LiveOSStyle
    var cornerRadius: CGFloat = 20
    var padding: CGFloat = 15
    @ViewBuilder let content: () -> Content

    var body: some View {
        content()
            .padding(padding)
            .background(
                ZStack {
                    RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                        .fill(style.isDark ? .ultraThinMaterial : .regularMaterial)
                    RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                        .fill(style.cardFill)
                }
            )
            .overlay(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .strokeBorder(
                        LinearGradient(
                            colors: [
                                Color.white.opacity(style.isDark ? 0.22 : 0.85),
                                style.cardBorder.opacity(0.45)
                            ],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        ),
                        lineWidth: 1
                    )
            )
            .shadow(color: Color.black.opacity(style.isDark ? 0.28 : 0.08), radius: 22, x: 0, y: 10)
    }
}

// MARK: - Contextual Widget Switcher

struct ContextualLiveWidgetView: View {
    let kind: ContextualWidgetKind
    let style: LiveOSStyle
    let triggerKey: Int
    let isPlaying: Bool
    let songTime: TimeInterval
    var audioLevels: [Float] = []
    var hasLiveAudio: Bool = false

    private var cardHeight: CGFloat {
        if case .messages(_, let bubbles, _, _) = kind {
            switch bubbles.count {
            case 5...: return 226
            case 4: return 204
            case 3: return 182
            case 2: return 160
            default: return 148
            }
        }
        return 154
    }

    var body: some View {
        FrostedGlassCard(style: style, cornerRadius: 20, padding: 14) {
            widgetBody
        }
        .frame(maxWidth: .infinity)
        .frame(height: cardHeight)
        .animation(.spring(response: 0.38, dampingFraction: 0.84), value: cardHeight)
    }

    @ViewBuilder
    private var widgetBody: some View {
        switch kind {
        case .ambientAudio:
            AmbientAudioWidget(style: style, isPlaying: isPlaying, songTime: songTime, audioLevels: audioLevels, hasLiveAudio: hasLiveAudio)
        case .maps(let destination, let subtitle, let statusTag, let mode):
            AppleMapsWidget(style: style, destination: destination, subtitle: subtitle, statusTag: statusTag, mode: mode, triggerKey: triggerKey)
        case .wallet(let cardTitle, let balance, let merchant, let amount):
            AppleWalletWidget(style: style, cardTitle: cardTitle, balance: balance, merchant: merchant, amount: amount, triggerKey: triggerKey)
        case .stocks(let ticker, let subtitle, let deltaText, let isPositive):
            StocksWidget(style: style, ticker: ticker, subtitle: subtitle, deltaText: deltaText, isPositive: isPositive, triggerKey: triggerKey)
        case .messages(let sender, let bubbles, let statusTag, let isRead):
            MessagesWidget(style: style, sender: sender, bubbles: bubbles, statusTag: statusTag, isRead: isRead, triggerKey: triggerKey)
        case .phone(let contact, let subtitle, let direction):
            PhoneCallWidget(style: style, contact: contact, subtitle: subtitle, direction: direction, triggerKey: triggerKey)
        case .gameCenter(let title, let badge, let rankLabel, let isTrophy):
            GameCenterWidget(style: style, title: title, badge: badge, rankLabel: rankLabel, isTrophy: isTrophy, triggerKey: triggerKey)
        case .weather(let condition, let temp, let detail, let symbol, let high, let low):
            WeatherWidget(style: style, condition: condition, temp: temp, detail: detail, symbol: symbol, high: high, low: low)
        case .boardingPass(let origin, let dest, let flight, let gate, let seat):
            BoardingPassWidget(style: style, origin: origin, dest: dest, flight: flight, gate: gate, seat: seat, triggerKey: triggerKey)
        case .siri(let query, let reply):
            SiriWidget(style: style, query: query, reply: reply, songTime: songTime, triggerKey: triggerKey)
        case .noiseMeter(let label, let dbValue):
            NoiseMeterWidget(style: style, label: label, dbValue: dbValue, songTime: songTime, isPlaying: isPlaying, audioLevels: audioLevels, hasLiveAudio: hasLiveAudio)
        case .reminders(let title, let tag, let items):
            RemindersWidget(style: style, title: title, tag: tag, items: items, triggerKey: triggerKey)
        case .smartHome(let count, let subtitle, let tag):
            SmartHomeWidget(style: style, count: count, subtitle: subtitle, tag: tag, triggerKey: triggerKey)
        case .doorbell(let title, let subtitle, let tag):
            DoorbellWidget(style: style, title: title, subtitle: subtitle, tag: tag, songTime: songTime)
        case .targetRadar(let label, let accuracy, let tag):
            TargetRadarWidget(style: style, label: label, accuracy: accuracy, tag: tag, triggerKey: triggerKey)
        case .tradeOffer(let giveEmoji, let giveLabel, let getEmoji, let getLabel):
            TradeOfferWidget(style: style, giveEmoji: giveEmoji, giveLabel: giveLabel, getEmoji: getEmoji, getLabel: getLabel, triggerKey: triggerKey)
        case .heartPulse(let mood, let bpm, let detail):
            HeartPulseWidget(style: style, mood: mood, bpm: bpm, detail: detail, songTime: songTime)
        case .odometer(let title, let miles, let tag):
            OdometerWidget(style: style, title: title, miles: miles, tag: tag, songTime: songTime, isPlaying: isPlaying)
        case .growth(let title, let heightLabel, let detail):
            GrowthWidget(style: style, title: title, heightLabel: heightLabel, detail: detail, triggerKey: triggerKey)
        case .clock(let timeLabel, let label, let mode):
            ClockAlarmWidget(style: style, timeLabel: timeLabel, label: label, mode: mode, songTime: songTime)
        case .timer(let totalSeconds, let label, let cueStartTime):
            CountdownTimerWidget(style: style, totalSeconds: totalSeconds, label: label, cueStartTime: cueStartTime, songTime: songTime, isPlaying: isPlaying)
        case .battery(let percent, let isCharging, let detail):
            BatteryWidget(style: style, percent: percent, isCharging: isCharging, detail: detail, triggerKey: triggerKey)
        case .camera(let mode, let caption):
            CameraWidget(style: style, mode: mode, caption: caption, songTime: songTime)
        case .calendar(let month, let day, let eventTitle, let subtitle):
            CalendarWidget(style: style, month: month, day: day, eventTitle: eventTitle, subtitle: subtitle)
        case .fitness(let move, let exercise, let stand, let label):
            FitnessRingsWidget(style: style, move: move, exercise: exercise, stand: stand, label: label, triggerKey: triggerKey)
        case .focus(let modeName, let detail):
            FocusWidget(style: style, modeName: modeName, detail: detail, triggerKey: triggerKey)
        case .spotlight(let query, let resultHint, let isGoogle):
            SpotlightWidget(style: style, query: query, resultHint: resultHint, isGoogle: isGoogle, triggerKey: triggerKey)
        case .airdrop(let sender, let item):
            AirDropWidget(style: style, sender: sender, item: item, triggerKey: triggerKey)
        case .notes(let title, let bodyText):
            NotesWidget(style: style, title: title, bodyText: bodyText, triggerKey: triggerKey)
        case .dining(let title, let subtitle, let emoji):
            DiningWidget(style: style, title: title, subtitle: subtitle, emoji: emoji)
        case .love(let mood, let subtitle, let emoji, let isHeartbreak):
            LoveWidget(style: style, mood: mood, subtitle: subtitle, emoji: emoji, isHeartbreak: isHeartbreak, songTime: songTime)
        case .vinyl(let label, let subtitle):
            VinylWidget(style: style, label: label, subtitle: subtitle, songTime: songTime, isPlaying: isPlaying)
        case .musicPlayer(let title, let artist, let badge):
            MusicPlayerWidget(style: style, title: title, artist: artist, badge: badge, songTime: songTime, isPlaying: isPlaying, triggerKey: triggerKey)
        case .fashion(let item, let subtitle, let emoji):
            FashionWidget(style: style, item: item, subtitle: subtitle, emoji: emoji)
        case .socialFeed(let handle, let caption, let metric, let mode):
            SocialFeedWidget(style: style, handle: handle, caption: caption, metric: metric, mode: mode, songTime: songTime, triggerKey: triggerKey)
        case .arcadeGame(let title, let detail, let badge, let mode):
            ArcadeGameWidget(style: style, title: title, detail: detail, badge: badge, mode: mode, triggerKey: triggerKey)
        case .scanner(let title, let count, let emoji, let subtitle):
            OriginalityScannerWidget(style: style, title: title, count: count, emoji: emoji, subtitle: subtitle, triggerKey: triggerKey)
        case .voiceMemo(let title, let durationLabel):
            VoiceMemoWidget(style: style, title: title, durationLabel: durationLabel, songTime: songTime, isPlaying: isPlaying)
        case .translate(let sourceLang, let sourceText, let targetLang, let targetText):
            TranslateWidget(style: style, sourceLang: sourceLang, sourceText: sourceText, targetLang: targetLang, targetText: targetText, triggerKey: triggerKey)
        case .compass(let heading, let direction, let detail):
            CompassWidget(style: style, heading: heading, direction: direction, detail: detail, triggerKey: triggerKey)
        case .calculator(let expression, let result):
            CalculatorWidget(style: style, expression: expression, result: result, triggerKey: triggerKey)
        case .radio(let frequency, let station):
            RadioTunerWidget(style: style, frequency: frequency, station: station, songTime: songTime, isPlaying: isPlaying)
        case .screenTime(let title, let hours, let subtitle):
            ScreenTimeWidget(style: style, title: title, hours: hours, subtitle: subtitle, triggerKey: triggerKey)
        case .faceID(let isUnlocked, let title, let detail):
            FaceIDWidget(style: style, isUnlocked: isUnlocked, title: title, detail: detail, triggerKey: triggerKey)
        case .extended(let data):
            ExtendedLiveWidgetView(data: data, style: style, triggerKey: triggerKey, isPlaying: isPlaying, songTime: songTime)
        }
    }
}

// MARK: - 1. Ambient Audio Widget (Default — Live Audio-Reactive Pulse!)

private struct AmbientAudioWidget: View {
    let style: LiveOSStyle
    let isPlaying: Bool
    let songTime: TimeInterval
    let audioLevels: [Float]
    let hasLiveAudio: Bool

    var body: some View {
        let reactive = isPlaying && hasLiveAudio && audioLevels.count == 18
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                HStack(spacing: 6) {
                    Image(systemName: "waveform")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundColor(style.accent)
                    Text("Live Pulse")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundColor(style.primaryText)
                }
                Spacer()
                Text(reactive ? "LIVE AUDIO" : (isPlaying ? "SYNCED" : "PAUSED"))
                    .font(.system(size: 9, weight: .bold, design: .rounded))
                    .tracking(0.6)
                    .foregroundColor(isPlaying ? Color(hex: 0x30D158) : style.secondaryText)
            }

            Spacer(minLength: 0)

            HStack(alignment: .bottom, spacing: 5) {
                ForEach(0..<18, id: \.self) { i in
                    let barH: CGFloat = {
                        if reactive {
                            let lvl = Double(max(0, min(1, audioLevels[i])))
                            return CGFloat(max(6, 6 + lvl * 54))
                        } else if isPlaying {
                            let phase = songTime * 5.2 + Double(i) * 0.55
                            let base = 0.22 + 0.65 * abs(sin(phase) * cos(phase * 0.42 + Double(i) * 0.2))
                            return CGFloat(max(8, base * 58))
                        } else {
                            return CGFloat(10 + (i % 3) * 5)
                        }
                    }()
                    Capsule()
                        .fill(
                            LinearGradient(
                                colors: [style.accent, style.accent.opacity(0.45)],
                                startPoint: .top,
                                endPoint: .bottom
                            )
                        )
                        .frame(maxWidth: .infinity)
                        .frame(height: barH)
                        .animation(.easeOut(duration: reactive ? 0.08 : 0.14), value: barH)
                }
            }
            .frame(height: 60, alignment: .bottom)

            HStack {
                Text(reactive ? "Real-time system audio spectrum" : "Contextual widgets react automatically to lyrics")
                    .font(.system(size: 10, weight: .medium))
                    .foregroundColor(style.secondaryText)
                    .lineLimit(1)
                Spacer()
            }
        }
    }
}

// MARK: - 2. Apple Maps Widget

private struct AppleMapsWidget: View {
    let style: LiveOSStyle
    let destination: String
    let subtitle: String
    let statusTag: String
    let mode: MapsMode
    let triggerKey: Int

    @State private var routeProgress: CGFloat = 0.22
    @State private var pulse = false

    private let routeStartT: CGFloat = 0.20
    private let routeEndT: CGFloat = 0.72

    // Single shared cubic Bezier curve so the street, blue route, and pin are 100% locked together!
    private static func streetControlPoints(in size: CGSize) -> (CGPoint, CGPoint, CGPoint, CGPoint) {
        let p0 = CGPoint(x: 0, y: size.height * 0.76)
        let c1 = CGPoint(x: size.width * 0.34, y: size.height * 0.62)
        let c2 = CGPoint(x: size.width * 0.66, y: size.height * 0.28)
        let p3 = CGPoint(x: size.width, y: size.height * 0.20)
        return (p0, c1, c2, p3)
    }

    private static func pointOnStreet(in size: CGSize, t: CGFloat) -> CGPoint {
        let (p0, c1, c2, p3) = streetControlPoints(in: size)
        let mt = 1 - t
        let x = mt*mt*mt*p0.x + 3*mt*mt*t*c1.x + 3*mt*t*t*c2.x + t*t*t*p3.x
        let y = mt*mt*mt*p0.y + 3*mt*mt*t*c1.y + 3*mt*t*t*c2.y + t*t*t*p3.y
        return CGPoint(x: x, y: y)
    }

    var body: some View {
        GeometryReader { geo in
            let size = geo.size
            let startPt = Self.pointOnStreet(in: size, t: routeStartT)
            let endPt = Self.pointOnStreet(in: size, t: routeEndT)

            ZStack {
                // Stylized Apple Maps vector backdrop with the EXACT shared major avenue
                Canvas { context, sz in
                    let roadColor = style.isDark ? Color.white.opacity(0.11) : Color.black.opacity(0.08)
                    let majorRoad = style.isDark ? Color.white.opacity(0.20) : Color.white.opacity(0.88)
                    let parkColor = Color(hex: 0x30D158, opacity: style.isDark ? 0.14 : 0.22)

                    context.fill(Path(roundedRect: CGRect(x: sz.width * 0.56, y: 8, width: 72, height: 42), cornerRadius: 8), with: .color(parkColor))
                    context.fill(Path(roundedRect: CGRect(x: 10, y: sz.height * 0.58, width: 58, height: 34), cornerRadius: 8), with: .color(parkColor))

                    for i in 1...4 {
                        let y = sz.height * CGFloat(i) / 5.0
                        var p = Path()
                        p.move(to: CGPoint(x: 0, y: y))
                        p.addLine(to: CGPoint(x: sz.width, y: y + (i % 2 == 0 ? 6 : -6)))
                        context.stroke(p, with: .color(roadColor), lineWidth: 2)
                    }
                    for j in 1...5 {
                        let x = sz.width * CGFloat(j) / 6.0
                        var p = Path()
                        p.move(to: CGPoint(x: x, y: 0))
                        p.addLine(to: CGPoint(x: x - 10, y: sz.height))
                        context.stroke(p, with: .color(roadColor), lineWidth: 2)
                    }

                    // Draw the major street from our single shared Bezier!
                    let (p0, c1, c2, p3) = Self.streetControlPoints(in: sz)
                    var ave = Path()
                    ave.move(to: p0)
                    ave.addCurve(to: p3, control1: c1, control2: c2)
                    context.stroke(ave, with: .color(majorRoad), style: StrokeStyle(lineWidth: 6, lineCap: .round))
                }
                .clipShape(RoundedRectangle(cornerRadius: 13, style: .continuous))
                .background(
                    RoundedRectangle(cornerRadius: 13, style: .continuous)
                        .fill(style.isDark ? Color(hex: 0x16221F).opacity(0.65) : Color(hex: 0xE6F2EB).opacity(0.75))
                )

                if mode == .surrounded {
                    let centerPt = Self.pointOnStreet(in: size, t: 0.50)
                    Circle()
                        .stroke(Color(hex: 0xFF453A, opacity: 0.45), lineWidth: 2)
                        .frame(width: pulse ? 92 : 52, height: pulse ? 92 : 52)
                        .opacity(pulse ? 0.15 : 0.75)
                        .position(centerPt)

                    ForEach(0..<4, id: \.self) { idx in
                        let angle = Double(idx) * (.pi / 2.0) + 0.45
                        Circle()
                            .fill(Color(hex: 0xFF9F0A))
                            .frame(width: 8, height: 8)
                            .shadow(color: Color(hex: 0xFF9F0A).opacity(0.8), radius: 4)
                            .position(x: centerPt.x + CGFloat(cos(angle) * 32), y: centerPt.y + CGFloat(sin(angle) * 24))
                    }

                    Image(systemName: "exclamationmark.circle.fill")
                        .font(.system(size: 20, weight: .bold))
                        .foregroundColor(Color(hex: 0xFF453A))
                        .shadow(color: Color(hex: 0xFF453A).opacity(0.7), radius: 6)
                        .scaleEffect(pulse ? 1.12 : 0.96)
                        .position(centerPt)
                } else {
                    // Blue route trimmed directly along the EXACT SAME street Bezier curve!
                    SharedStreetShape()
                        .trim(from: routeStartT, to: max(routeStartT + 0.01, routeProgress))
                        .stroke(Color(hex: 0x0A84FF), style: StrokeStyle(lineWidth: 4.5, lineCap: .round))
                        .shadow(color: Color(hex: 0x0A84FF).opacity(0.5), radius: 4)

                    // Start user dot
                    Circle()
                        .fill(Color.white)
                        .frame(width: 10, height: 10)
                        .overlay(Circle().fill(Color(hex: 0x0A84FF)).frame(width: 6, height: 6))
                        .position(startPt)

                    if mode == .ride {
                        // Ride-hailing car marker moving toward pickup along the street!
                        let carPt = Self.pointOnStreet(in: size, t: max(routeStartT, min(routeEndT, routeProgress)))
                        Image(systemName: "car.fill")
                            .font(.system(size: 13, weight: .bold))
                            .foregroundColor(.white)
                            .padding(5)
                            .background(Circle().fill(Color(hex: 0x0A84FF)))
                            .shadow(color: Color(hex: 0x0A84FF).opacity(0.8), radius: 6)
                            .position(carPt)
                    } else {
                        // Destination pin anchored right on the curve end!
                        Image(systemName: "mappin.circle.fill")
                            .font(.system(size: 22, weight: .bold))
                            .foregroundColor(Color(hex: 0x34C759))
                            .background(Circle().fill(Color.black.opacity(0.55)).frame(width: 16, height: 16))
                            .shadow(color: Color(hex: 0x34C759).opacity(0.8), radius: 6)
                            .scaleEffect(pulse ? 1.10 : 0.96)
                            .position(endPt)
                    }
                }

                // Header & footer overlays
                VStack(alignment: .leading) {
                    HStack {
                        HStack(spacing: 5) {
                            Image(systemName: mode == .ride ? "car.fill" : "map.fill")
                                .font(.system(size: 10, weight: .bold))
                                .foregroundColor(mode == .ride ? Color(hex: 0x0A84FF) : Color(hex: 0x34C759))
                            Text(mode == .ride ? "Ride" : "Maps")
                                .font(.system(size: 11, weight: .bold))
                                .foregroundColor(style.primaryText)
                        }
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(style.isDark ? Color.black.opacity(0.45) : Color.white.opacity(0.78))
                        .clipShape(Capsule())

                        Spacer()

                        Text(statusTag)
                            .font(.system(size: 9.5, weight: .bold))
                            .foregroundColor(mode == .surrounded ? Color(hex: 0xFF453A) : (mode == .ride ? Color(hex: 0x0A84FF) : Color(hex: 0x34C759)))
                            .padding(.horizontal, 7)
                            .padding(.vertical, 3)
                            .background(style.isDark ? Color.black.opacity(0.45) : Color.white.opacity(0.78))
                            .clipShape(Capsule())
                    }

                    Spacer()

                    VStack(alignment: .leading, spacing: 1) {
                        Text(destination)
                            .font(.system(size: 15, weight: .bold))
                            .foregroundColor(style.primaryText)
                            .lineLimit(1)
                        Text(subtitle)
                            .font(.system(size: 10.5, weight: .medium))
                            .foregroundColor(style.secondaryText)
                            .lineLimit(1)
                    }
                    .padding(.horizontal, 9)
                    .padding(.vertical, 6)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(style.isDark ? Color.black.opacity(0.48) : Color.white.opacity(0.80))
                    .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                }
                .padding(8)
            }
        }
        .onAppear {
            routeProgress = routeStartT
            withAnimation(.spring(response: 0.95, dampingFraction: 0.82)) {
                routeProgress = routeEndT
            }
            withAnimation(.easeInOut(duration: 1.1).repeatForever(autoreverses: true)) {
                pulse = true
            }
        }
        .id(triggerKey)
    }
}

private struct SharedStreetShape: Shape {
    func path(in rect: CGRect) -> Path {
        let sz = rect.size
        let p0 = CGPoint(x: rect.minX, y: rect.minY + sz.height * 0.76)
        let c1 = CGPoint(x: rect.minX + sz.width * 0.34, y: rect.minY + sz.height * 0.62)
        let c2 = CGPoint(x: rect.minX + sz.width * 0.66, y: rect.minY + sz.height * 0.28)
        let p3 = CGPoint(x: rect.maxX, y: rect.minY + sz.height * 0.20)
        var p = Path()
        p.move(to: p0)
        p.addCurve(to: p3, control1: c1, control2: c2)
        return p
    }
}

// MARK: - 3. Multi-Bubble iMessage Thread Widget

private struct MessagesWidget: View {
    let style: LiveOSStyle
    let sender: String
    let bubbles: [ChatBubbleItem]
    let statusTag: String
    let isRead: Bool
    let triggerKey: Int

    private static let timeFormatter: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "h:mm a"
        return f
    }()

    var body: some View {
        let nowLabel = Self.timeFormatter.string(from: Date())
        let lastIsOutgoing = bubbles.last?.direction == .outgoing
        let compact = bubbles.count >= 4

        VStack(alignment: .leading, spacing: 0) {
            // Centered Apple Messages timestamp & subtle contact header
            HStack(spacing: 6) {
                Circle()
                    .fill(
                        LinearGradient(
                            colors: [style.accent, style.accent.opacity(0.65)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                    .frame(width: 18, height: 18)
                    .overlay(
                        Text(String(sender.prefix(1)).uppercased())
                            .font(.system(size: 8.5, weight: .bold))
                            .foregroundColor(.white)
                    )

                Text(sender)
                    .font(.system(size: 11, weight: .bold))
                    .foregroundColor(style.primaryText)
                    .lineLimit(1)

                Spacer()

                Text("Today \(nowLabel)")
                    .font(.system(size: 8.5, weight: .medium))
                    .foregroundColor(style.secondaryText)
            }
            .padding(.bottom, compact ? 5 : 7)

            // Multi-bubble rolling iMessage thread:
            // tight 2.5pt gap between same-sender bubbles, 8pt gap when speaker switches!
            VStack(spacing: 0) {
                ForEach(Array(bubbles.enumerated()), id: \.element.id) { idx, item in
                    let prevSameDir = idx > 0 && (bubbles[idx - 1].direction == item.direction)
                    let nextSameDir = (idx + 1 < bubbles.count) && (bubbles[idx + 1].direction == item.direction)
                    let showTail = !nextSameDir
                    let topGap: CGFloat = idx == 0 ? 0 : (prevSameDir ? 2.0 : (compact ? 6.5 : 7.5))

                    ChatBubbleRowView(
                        item: item,
                        showTail: showTail,
                        compact: compact,
                        style: style
                    )
                    .padding(.top, topGap)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)

            // Authentic iMessage delivery / read receipt right under outgoing turns
            if lastIsOutgoing {
                HStack {
                    Spacer()
                    Text(isRead ? "Read \(nowLabel)" : statusTag)
                        .font(.system(size: 8.5, weight: .semibold))
                        .foregroundColor(style.secondaryText)
                }
                .padding(.top, 3)
            }
        }
    }
}

private struct ChatBubbleRowView: View {
    let item: ChatBubbleItem
    let showTail: Bool
    let compact: Bool
    let style: LiveOSStyle

    @State private var visible: Bool

    init(item: ChatBubbleItem, showTail: Bool, compact: Bool, style: LiveOSStyle) {
        self.item = item
        self.showTail = showTail
        self.compact = compact
        self.style = style
        _visible = State(initialValue: !item.isNewOnThisLine)
    }

    var body: some View {
        let isOut = item.direction == .outgoing
        let bubbleFill: Color = isOut
            ? Color(hex: 0x1890FF)
            : (style.isDark ? Color(hex: 0x3E3E43) : Color(hex: 0xECECF0))

        HStack(spacing: 0) {
            if isOut { Spacer(minLength: 28) }

            Text(item.text)
                .font(.system(size: compact ? 10.5 : 11.5, weight: .medium))
                .foregroundColor(isOut ? .white : (style.isDark ? .white.opacity(0.96) : style.primaryText))
                .lineLimit(2)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, compact ? 9.5 : 10.5)
                .padding(.vertical, compact ? 4.0 : 5.0)
                .background(
                    IMessageBubbleShape(isOutgoing: isOut, hasTail: showTail)
                        .fill(bubbleFill)
                        .overlay(
                            IMessageBubbleShape(isOutgoing: isOut, hasTail: showTail)
                                .stroke(Color.white.opacity(isOut ? 0.16 : (style.isDark ? 0.10 : 0.0)), lineWidth: 0.6)
                        )
                )
                .padding(.trailing, isOut && showTail ? 3 : 0)
                .padding(.leading, !isOut && showTail ? 3 : 0)

            if !isOut { Spacer(minLength: 28) }
        }
        .opacity(visible ? 1.0 : 0.0)
        .scaleEffect(visible ? 1.0 : 0.80, anchor: isOut ? .bottomTrailing : .bottomLeading)
        .offset(y: visible ? 0 : 7)
        .onAppear {
            guard !visible else { return }
            withAnimation(.spring(response: 0.34, dampingFraction: 0.76).delay(item.staggerDelay)) {
                visible = true
            }
        }
    }
}

/// Single continuous non-self-intersecting iMessage bubble outline (zero winding-order cutout!).
private struct IMessageBubbleShape: Shape {
    let isOutgoing: Bool
    let hasTail: Bool

    func path(in rect: CGRect) -> Path {
        let w = rect.width
        let h = rect.height
        let r = min(14, min(w, h) * 0.48)

        guard hasTail && w > r * 2 && h > 14 else {
            return Path(roundedRect: rect, cornerRadius: r, style: .continuous)
        }

        let ox = rect.minX
        let oy = rect.minY
        var p = Path()

        if isOutgoing {
            // Single clockwise outline with smooth Apple iMessage bottom-right tail
            let tailStartY = max(r, h - 10)
            p.move(to: CGPoint(x: ox + r, y: oy))
            p.addLine(to: CGPoint(x: ox + w - r, y: oy))
            p.addQuadCurve(to: CGPoint(x: ox + w, y: oy + r), control: CGPoint(x: ox + w, y: oy))
            p.addLine(to: CGPoint(x: ox + w, y: oy + tailStartY))
            // Smooth outward flare to bottom-right tip
            p.addCurve(
                to: CGPoint(x: ox + w + 3.5, y: oy + h + 1.2),
                control1: CGPoint(x: ox + w, y: oy + h - 3.5),
                control2: CGPoint(x: ox + w + 1.4, y: oy + h - 0.5)
            )
            // Concave sweep back into bottom edge
            p.addCurve(
                to: CGPoint(x: ox + w - 9.5, y: oy + h),
                control1: CGPoint(x: ox + w - 0.8, y: oy + h + 1.4),
                control2: CGPoint(x: ox + w - 5.2, y: oy + h + 0.4)
            )
            p.addLine(to: CGPoint(x: ox + r, y: oy + h))
            p.addQuadCurve(to: CGPoint(x: ox, y: oy + h - r), control: CGPoint(x: ox, y: oy + h))
            p.addLine(to: CGPoint(x: ox, y: oy + r))
            p.addQuadCurve(to: CGPoint(x: ox + r, y: oy), control: CGPoint(x: ox, y: oy))
            p.closeSubpath()
        } else {
            // Exact mirror for incoming left-aligned bubble with bottom-left tail
            let tailStartY = max(r, h - 10)
            p.move(to: CGPoint(x: ox + w - r, y: oy))
            p.addLine(to: CGPoint(x: ox + r, y: oy))
            p.addQuadCurve(to: CGPoint(x: ox, y: oy + r), control: CGPoint(x: ox, y: oy))
            p.addLine(to: CGPoint(x: ox, y: oy + tailStartY))
            // Smooth outward flare to bottom-left tip
            p.addCurve(
                to: CGPoint(x: ox - 3.5, y: oy + h + 1.2),
                control1: CGPoint(x: ox, y: oy + h - 3.5),
                control2: CGPoint(x: ox - 1.4, y: oy + h - 0.5)
            )
            // Concave sweep back into bottom edge
            p.addCurve(
                to: CGPoint(x: ox + 9.5, y: oy + h),
                control1: CGPoint(x: ox + 0.8, y: oy + h + 1.4),
                control2: CGPoint(x: ox + 5.2, y: oy + h + 0.4)
            )
            p.addLine(to: CGPoint(x: ox + w - r, y: oy + h))
            p.addQuadCurve(to: CGPoint(x: ox + w, y: oy + h - r), control: CGPoint(x: ox + w, y: oy + h))
            p.addLine(to: CGPoint(x: ox + w, y: oy + r))
            p.addQuadCurve(to: CGPoint(x: ox + w - r, y: oy), control: CGPoint(x: ox + w, y: oy))
            p.closeSubpath()
        }

        return p
    }
}

// MARK: - 3B. Live Ticking Apple Clock Countdown Timer Widget

private struct CountdownTimerWidget: View {
    let style: LiveOSStyle
    let totalSeconds: Int
    let label: String
    let cueStartTime: TimeInterval
    let songTime: TimeInterval
    let isPlaying: Bool

    var body: some View {
        let orange = Color(hex: 0xFF9F0A)
        let elapsed = max(0, songTime - cueStartTime)
        let remaining = max(0, Double(max(1, totalSeconds)) - elapsed)
        // Unwind 1:1 for short timers (<= 60s), and smoothly sweep each 60s cycle for multi-minute timers
        // so the orange ring visibly diminishes clockwise every single second like Apple's real iOS Timer!
        let visualFrac: Double = {
            if totalSeconds <= 60 {
                return max(0.0, min(1.0, remaining / Double(max(1, totalSeconds))))
            }
            if remaining <= 0 { return 0.0 }
            let intoMinute = elapsed.truncatingRemainder(dividingBy: 60.0)
            return max(0.015, min(1.0, 1.0 - (intoMinute / 60.0)))
        }()
        let remInt = Int(ceil(remaining))
        let formatted: String = {
            let hrs = remInt / 3600
            let mins = (remInt % 3600) / 60
            let secs = remInt % 60
            if hrs > 0 {
                return String(format: "%d:%02d:%02d", hrs, mins, secs)
            }
            return String(format: "%02d:%02d", mins, secs)
        }()

        VStack(alignment: .leading, spacing: 8) {
            HStack {
                HStack(spacing: 5) {
                    Image(systemName: "timer")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundColor(orange)
                    Text("Timer")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundColor(style.primaryText)
                }
                Spacer()
                Text(isPlaying ? "COUNTING DOWN" : "PAUSED")
                    .font(.system(size: 8.5, weight: .bold, design: .rounded))
                    .tracking(0.5)
                    .foregroundColor(orange)
                    .padding(.horizontal, 7)
                    .padding(.vertical, 2.5)
                    .background(Capsule().fill(orange.opacity(0.16)))
            }

            HStack(alignment: .center, spacing: 14) {
                // Live unwinding iOS Timer progress ring (recedes clockwise from 12 o'clock!)
                ZStack {
                    Circle()
                        .stroke(orange.opacity(0.20), lineWidth: 5.5)
                        .frame(width: 56, height: 56)
                    Circle()
                        .trim(from: CGFloat(1.0 - visualFrac), to: 1.0)
                        .stroke(
                            LinearGradient(colors: [orange, Color(hex: 0xFFD60A)], startPoint: .topLeading, endPoint: .bottomTrailing),
                            style: StrokeStyle(lineWidth: 5.5, lineCap: .round)
                        )
                        .rotationEffect(.degrees(-90))
                        .frame(width: 56, height: 56)
                        .shadow(color: orange.opacity(0.5), radius: 5)

                    Image(systemName: isPlaying ? "pause.fill" : "play.fill")
                        .font(.system(size: 16, weight: .bold))
                        .foregroundColor(orange)
                }

                VStack(alignment: .leading, spacing: 2) {
                    Text(formatted)
                        .font(.system(size: 32, weight: .light, design: .rounded))
                        .monospacedDigit()
                        .foregroundColor(orange)
                        .lineLimit(1)
                        .minimumScaleFactor(0.75)

                    Text(label)
                        .font(.system(size: 11.5, weight: .semibold))
                        .foregroundColor(style.primaryText)
                        .lineLimit(1)
                }

                Spacer(minLength: 0)
            }

            Spacer(minLength: 0)

            HStack(spacing: 8) {
                HStack(spacing: 4) {
                    Circle()
                        .fill(orange)
                        .frame(width: 6, height: 6)
                        .opacity(isPlaying ? (0.45 + 0.55 * abs(sin(songTime * 3.14))) : 0.4)
                    Text("Live Activity")
                        .font(.system(size: 9.5, weight: .medium))
                        .foregroundColor(style.secondaryText)
                }
                Spacer()
                Text("Cancel")
                    .font(.system(size: 9.5, weight: .bold))
                    .foregroundColor(style.secondaryText)
                    .padding(.horizontal, 9)
                    .padding(.vertical, 3)
                    .background(Capsule().fill(style.trackFill))
            }
        }
    }
}

// MARK: - 3C. Mini Apple Music Player Widget ("play this song", "put it on repeat", etc.)

private struct MusicPlayerWidget: View {
    let style: LiveOSStyle
    let title: String
    let artist: String
    let badge: String
    let songTime: TimeInterval
    let isPlaying: Bool
    let triggerKey: Int

    @State private var barSlide: CGFloat = 0.20

    var body: some View {
        let pink = Color(hex: 0xFA2D48)
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                HStack(spacing: 5) {
                    Image(systemName: "music.note")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundColor(pink)
                    Text("Music")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundColor(style.primaryText)
                }
                Spacer()
                Text(badge)
                    .font(.system(size: 8.5, weight: .bold, design: .rounded))
                    .tracking(0.5)
                    .foregroundColor(pink)
                    .padding(.horizontal, 7)
                    .padding(.vertical, 2.5)
                    .background(Capsule().fill(pink.opacity(0.18)))
            }

            HStack(spacing: 11) {
                ZStack {
                    RoundedRectangle(cornerRadius: 11, style: .continuous)
                        .fill(
                            LinearGradient(
                                colors: [pink, Color(hex: 0xFF6B81)],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                        )
                        .frame(width: 46, height: 46)
                        .shadow(color: pink.opacity(0.45), radius: 8, y: 3)

                    Image(systemName: "music.note")
                        .font(.system(size: 20, weight: .bold))
                        .foregroundColor(.white)
                        .scaleEffect(isPlaying ? (1.0 + 0.06 * sin(songTime * 5.2)) : 1.0)
                }

                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(.system(size: 14.5, weight: .bold))
                        .foregroundColor(style.primaryText)
                        .lineLimit(1)
                    Text(artist)
                        .font(.system(size: 11, weight: .medium))
                        .foregroundColor(style.secondaryText)
                        .lineLimit(1)
                }

                Spacer(minLength: 4)

                HStack(spacing: 2.5) {
                    ForEach(0..<4, id: \.self) { i in
                        let h = isPlaying ? CGFloat(6 + 11 * abs(sin(songTime * 6.0 + Double(i) * 0.9))) : 5
                        Capsule()
                            .fill(pink)
                            .frame(width: 3, height: h)
                    }
                }
                .frame(height: 18, alignment: .bottom)
            }

            Spacer(minLength: 0)

            VStack(spacing: 6) {
                GeometryReader { geo in
                    ZStack(alignment: .leading) {
                        Capsule().fill(style.trackFill).frame(height: 4)
                        Capsule()
                            .fill(pink)
                            .frame(width: max(12, geo.size.width * barSlide), height: 4)
                    }
                }
                .frame(height: 4)

                HStack(spacing: 26) {
                    Spacer()
                    Image(systemName: "backward.fill")
                        .font(.system(size: 11))
                        .foregroundColor(style.primaryText.opacity(0.7))
                    Image(systemName: isPlaying ? "pause.fill" : "play.fill")
                        .font(.system(size: 14, weight: .bold))
                        .foregroundColor(style.primaryText)
                    Image(systemName: "forward.fill")
                        .font(.system(size: 11))
                        .foregroundColor(style.primaryText.opacity(0.7))
                    Spacer()
                }
            }
        }
        .onAppear {
            barSlide = 0.16
            withAnimation(.easeOut(duration: 0.95)) {
                barSlide = 0.62
            }
        }
        .id(triggerKey)
    }
}

// MARK: - 4. Game Center / Leaderboard & Level Max Widget

private struct GameCenterWidget: View {
    let style: LiveOSStyle
    let title: String
    let badge: String
    let rankLabel: String
    let isTrophy: Bool
    let triggerKey: Int

    @State private var barProgress: CGFloat = 0.0

    var body: some View {
        VStack(alignment: .leading, spacing: 9) {
            HStack {
                Text(isTrophy ? "LEVEL MAX" : "Leaderboard")
                    .font(.system(size: 10.5, weight: .bold, design: .rounded))
                    .tracking(0.6)
                    .foregroundColor(isTrophy ? Color(hex: 0xF5B942) : style.primaryText)
                Spacer()
                Text(badge)
                    .font(.system(size: 9.5, weight: .bold))
                    .foregroundColor(Color(hex: 0xF5B942))
            }

            if isTrophy {
                HStack(spacing: 12) {
                    ZStack {
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .fill(Color(hex: 0xF5B942, opacity: 0.16))
                            .frame(width: 46, height: 46)
                        Text("🏆")
                            .font(.system(size: 26))
                    }
                    VStack(alignment: .leading, spacing: 2) {
                        Text(title)
                            .font(.system(size: 16, weight: .heavy))
                            .foregroundColor(style.primaryText)
                            .lineLimit(1)
                        Text(rankLabel)
                            .font(.system(size: 10.5, weight: .medium))
                            .foregroundColor(style.secondaryText)
                    }
                    Spacer()
                }

                Spacer(minLength: 0)

                ZStack(alignment: .leading) {
                    Capsule()
                        .fill(style.trackFill)
                        .frame(height: 8)
                    Capsule()
                        .fill(
                            LinearGradient(
                                colors: [Color(hex: 0xFF9F0A), Color(hex: 0xFFD60A)],
                                startPoint: .leading,
                                endPoint: .trailing
                            )
                        )
                        .frame(maxWidth: .infinity)
                        .scaleEffect(x: barProgress, y: 1, anchor: .leading)
                        .frame(height: 8)
                        .shadow(color: Color(hex: 0xFFD60A).opacity(0.6), radius: 6)
                }
            } else {
                VStack(spacing: 5) {
                    leaderboardRow(rank: "#1", name: "US 👑", tag: "unbeaten", active: true)
                    leaderboardRow(rank: "#2", name: "them", tag: "", active: false)
                    leaderboardRow(rank: "#3", name: "rivals", tag: "", active: false)
                }
                Spacer(minLength: 0)
            }
        }
        .onAppear {
            barProgress = 0.08
            withAnimation(.spring(response: 0.85, dampingFraction: 0.78)) {
                barProgress = 1.0
            }
        }
        .id(triggerKey)
    }

    private func leaderboardRow(rank: String, name: String, tag: String, active: Bool) -> some View {
        HStack {
            Text(rank)
                .font(.system(size: 11, weight: .bold, design: .rounded))
                .foregroundColor(active ? Color(hex: 0xF5B942) : style.secondaryText)
                .frame(width: 24, alignment: .leading)
            Text(name)
                .font(.system(size: 12, weight: active ? .bold : .medium))
                .foregroundColor(active ? style.primaryText : style.secondaryText)
            Spacer()
            if !tag.isEmpty {
                Text(tag)
                    .font(.system(size: 9.5, weight: .bold))
                    .foregroundColor(Color(hex: 0xF5B942))
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(Capsule().fill(Color(hex: 0xF5B942, opacity: 0.16)))
            }
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 5)
        .background(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(active ? Color(hex: 0xF5B942, opacity: 0.16) : style.trackFill.opacity(0.45))
        )
    }
}

// MARK: - 5. Stocks / Wealth Widget

private struct StocksWidget: View {
    let style: LiveOSStyle
    let ticker: String
    let subtitle: String
    let deltaText: String
    let isPositive: Bool
    let triggerKey: Int

    @State private var chartProgress: CGFloat = 0.0

    var body: some View {
        let tint = isPositive ? Color(hex: 0x30D158) : Color(hex: 0xFF453A)
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                HStack(spacing: 5) {
                    Image(systemName: isPositive ? "chart.line.uptrend.xyaxis" : "chart.line.downtrend.xyaxis")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundColor(tint)
                    Text("Stocks")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundColor(style.primaryText)
                }
                Spacer()
                Text(ticker)
                    .font(.system(size: 10, weight: .bold, design: .rounded))
                    .foregroundColor(style.secondaryText)
            }

            VStack(alignment: .leading, spacing: 1) {
                Text(deltaText)
                    .font(.system(size: 24, weight: .heavy, design: .rounded))
                    .foregroundColor(tint)
                Text(subtitle)
                    .font(.system(size: 10, weight: .medium))
                    .foregroundColor(style.secondaryText)
            }

            Spacer(minLength: 0)

            SparklinePath(positive: isPositive)
                .trim(from: 0, to: chartProgress)
                .stroke(tint, style: StrokeStyle(lineWidth: 2.8, lineCap: .round, lineJoin: .round))
                .frame(height: 46)
                .shadow(color: tint.opacity(0.45), radius: 5, y: 2)
        }
        .onAppear {
            chartProgress = 0
            withAnimation(.spring(response: 0.9, dampingFraction: 0.85)) {
                chartProgress = 1.0
            }
        }
        .id(triggerKey)
    }
}

private struct SparklinePath: Shape {
    let positive: Bool
    func path(in rect: CGRect) -> Path {
        let pts: [CGFloat] = positive
            ? [0.85, 0.72, 0.78, 0.56, 0.62, 0.42, 0.34, 0.38, 0.16, 0.08]
            : [0.15, 0.25, 0.20, 0.45, 0.42, 0.62, 0.58, 0.74, 0.82, 0.92]
        var p = Path()
        for (i, v) in pts.enumerated() {
            let x = rect.minX + rect.width * CGFloat(i) / CGFloat(pts.count - 1)
            let y = rect.minY + rect.height * v
            if i == 0 { p.move(to: CGPoint(x: x, y: y)) }
            else { p.addLine(to: CGPoint(x: x, y: y)) }
        }
        return p
    }
}

// MARK: - 6. Boarding Pass / Flight Widget

private struct BoardingPassWidget: View {
    let style: LiveOSStyle
    let origin: String
    let dest: String
    let flight: String
    let gate: String
    let seat: String
    let triggerKey: Int

    @State private var flyProgress: CGFloat = 0.0

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                HStack(spacing: 5) {
                    Image(systemName: "airplane.departure")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundColor(Color(hex: 0x5AC8FA))
                    Text("Boarding pass")
                        .font(.system(size: 11.5, weight: .semibold))
                        .foregroundColor(style.primaryText)
                }
                Spacer()
                Text("now")
                    .font(.system(size: 10))
                    .foregroundColor(style.secondaryText)
            }

            HStack(alignment: .center) {
                Text(origin)
                    .font(.system(size: 24, weight: .heavy, design: .rounded))
                    .foregroundColor(style.primaryText)

                GeometryReader { geo in
                    ZStack(alignment: .leading) {
                        Capsule()
                            .stroke(style.secondaryText.opacity(0.45), style: StrokeStyle(lineWidth: 1.5, dash: [4, 4]))
                            .frame(height: 1)
                        Image(systemName: "airplane")
                            .font(.system(size: 13, weight: .bold))
                            .foregroundColor(Color(hex: 0x5AC8FA))
                            .offset(x: max(0, (geo.size.width - 16) * flyProgress))
                    }
                    .frame(maxHeight: .infinity)
                }
                .frame(height: 20)

                Text(dest)
                    .font(.system(size: 24, weight: .heavy, design: .rounded))
                    .foregroundColor(style.primaryText)
            }

            Spacer(minLength: 0)

            HStack {
                ticketField("FLIGHT", flight)
                Spacer()
                ticketField("GATE", gate)
                Spacer()
                ticketField("SEAT", seat)
            }
        }
        .onAppear {
            flyProgress = 0
            withAnimation(.spring(response: 1.1, dampingFraction: 0.85)) {
                flyProgress = 0.85
            }
        }
        .id(triggerKey)
    }

    private func ticketField(_ label: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(label)
                .font(.system(size: 8.5, weight: .bold))
                .tracking(0.6)
                .foregroundColor(style.secondaryText)
            Text(value)
                .font(.system(size: 13, weight: .bold, design: .rounded))
                .foregroundColor(style.primaryText)
        }
    }
}

// MARK: - 7. Noise / Decibel Meter Widget

private struct NoiseMeterWidget: View {
    let style: LiveOSStyle
    let label: String
    let dbValue: Int
    let songTime: TimeInterval
    let isPlaying: Bool
    var audioLevels: [Float] = []
    var hasLiveAudio: Bool = false

    var body: some View {
        let reactive = isPlaying && hasLiveAudio && audioLevels.count >= 14
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                HStack(spacing: 5) {
                    Image(systemName: "waveform.path.ecg")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundColor(Color(hex: 0xFF9F0A))
                    Text("Noise")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundColor(style.primaryText)
                }
                Spacer()
                Text("\(dbValue) dB")
                    .font(.system(size: 13, weight: .heavy, design: .rounded))
                    .foregroundColor(Color(hex: 0xFF9F0A))
            }

            Spacer(minLength: 0)

            HStack(alignment: .bottom, spacing: 5) {
                ForEach(0..<14, id: \.self) { i in
                    let activeLevel: Double = {
                        if reactive {
                            let idx = min(audioLevels.count - 1, Int(Double(i) * Double(audioLevels.count) / 14.0))
                            return max(0.16, min(1.0, Double(audioLevels[idx]) * 1.1))
                        }
                        let wave = isPlaying ? (0.45 + 0.55 * abs(sin(songTime * 7.5 + Double(i) * 0.45))) : 0.35
                        return min(1.0, (Double(i + 1) / 14.0) * 0.72 + wave * 0.45)
                    }()
                    let col: Color = i < 6 ? Color(hex: 0x30D158) : (i < 10 ? Color(hex: 0xFF9F0A) : Color(hex: 0xFF453A))
                    RoundedRectangle(cornerRadius: 4, style: .continuous)
                        .fill(col)
                        .frame(maxWidth: .infinity)
                        .frame(height: max(10, CGFloat(activeLevel * 58)))
                        .animation(.easeOut(duration: reactive ? 0.08 : 0.12), value: activeLevel)
                }
            }
            .frame(height: 58, alignment: .bottom)

            Text(label)
                .font(.system(size: 10, weight: .bold, design: .rounded))
                .foregroundColor(Color(hex: 0xFF453A))
                .lineLimit(1)
        }
    }
}

// MARK: - 8. Reminders Checklist Widget

private struct RemindersWidget: View {
    let style: LiveOSStyle
    let title: String
    let tag: String
    let items: [String]
    let triggerKey: Int

    @State private var checkedCount = 0

    var body: some View {
        VStack(alignment: .leading, spacing: 9) {
            HStack {
                HStack(spacing: 5) {
                    Image(systemName: "checklist")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundColor(Color(hex: 0xFFD60A))
                    Text(title)
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundColor(style.primaryText)
                }
                Spacer()
                Text(tag)
                    .font(.system(size: 9.5, weight: .semibold))
                    .foregroundColor(style.secondaryText)
            }

            VStack(alignment: .leading, spacing: 8) {
                ForEach(Array(items.enumerated()), id: \.offset) { idx, item in
                    let done = idx < checkedCount
                    HStack(spacing: 9) {
                        Image(systemName: done ? "checkmark.circle.fill" : "circle")
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundColor(done ? Color(hex: 0xFFD60A) : style.secondaryText)
                            .scaleEffect(done ? 1.05 : 0.92)
                        Text(item)
                            .font(.system(size: 13, weight: done ? .semibold : .medium))
                            .foregroundColor(done ? style.primaryText : style.secondaryText)
                            .strikethrough(done, color: style.secondaryText.opacity(0.6))
                            .lineLimit(1)
                    }
                }
            }
            Spacer(minLength: 0)
        }
        .onAppear {
            checkedCount = 0
            for i in 1...items.count {
                DispatchQueue.main.asyncAfter(deadline: .now() + Double(i) * 0.24) {
                    withAnimation(.spring(response: 0.35, dampingFraction: 0.72)) {
                        checkedCount = i
                    }
                }
            }
        }
        .id(triggerKey)
    }
}

// MARK: - 9. Smart Home Widget

private struct SmartHomeWidget: View {
    let style: LiveOSStyle
    let count: String
    let subtitle: String
    let tag: String
    let triggerKey: Int

    @State private var glow = false

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                HStack(spacing: 5) {
                    Image(systemName: "house.fill")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundColor(Color(hex: 0x0A84FF))
                    Text("Home")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundColor(style.primaryText)
                }
                Spacer()
                Text(tag)
                    .font(.system(size: 9.5, weight: .bold))
                    .foregroundColor(Color(hex: 0x5AC8FA))
            }

            Spacer(minLength: 0)

            HStack(spacing: 14) {
                ZStack {
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .fill(Color(hex: 0x0A84FF, opacity: glow ? 0.28 : 0.16))
                        .frame(width: 62, height: 62)
                    Image(systemName: "lightbulb.fill")
                        .font(.system(size: 28, weight: .semibold))
                        .foregroundColor(Color(hex: 0xFFD60A))
                        .shadow(color: Color(hex: 0xFFD60A).opacity(glow ? 0.9 : 0.4), radius: glow ? 12 : 5)
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text(count)
                        .font(.system(size: 36, weight: .heavy, design: .rounded))
                        .foregroundColor(style.primaryText)
                    Text(subtitle)
                        .font(.system(size: 11.5, weight: .medium))
                        .foregroundColor(style.secondaryText)
                        .lineLimit(1)
                }
                Spacer()
            }

            Spacer(minLength: 0)
        }
        .onAppear {
            withAnimation(.easeInOut(duration: 1.0).repeatForever(autoreverses: true)) {
                glow = true
            }
        }
        .id(triggerKey)
    }
}

// MARK: - 10. Doorbell Camera Widget

private struct DoorbellWidget: View {
    let style: LiveOSStyle
    let title: String
    let subtitle: String
    let tag: String
    let songTime: TimeInterval

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                HStack(spacing: 5) {
                    Image(systemName: "video.fill")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundColor(Color(hex: 0xFF9F0A))
                    Text("Doorbell")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundColor(style.primaryText)
                }
                Spacer()
                Text(tag)
                    .font(.system(size: 9.5, weight: .bold))
                    .foregroundColor(Color(hex: 0xFF9F0A))
            }

            ZStack {
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(Color.black.opacity(0.68))

                VStack {
                    HStack {
                        HStack(spacing: 4) {
                            Circle()
                                .fill(Color(hex: 0xFF453A))
                                .frame(width: 6, height: 6)
                                .opacity(Int(songTime * 2) % 2 == 0 ? 1.0 : 0.35)
                            Text("REC")
                                .font(.system(size: 9, weight: .bold, design: .monospaced))
                                .foregroundColor(.white.opacity(0.9))
                        }
                        Spacer()
                        Image(systemName: "bell.badge.fill")
                            .font(.system(size: 12))
                            .foregroundColor(Color(hex: 0xFF9F0A))
                    }
                    Spacer()
                    VStack(alignment: .leading, spacing: 1) {
                        Text(title)
                            .font(.system(size: 14, weight: .bold))
                            .foregroundColor(.white)
                        Text(subtitle)
                            .font(.system(size: 10, weight: .medium))
                            .foregroundColor(.white.opacity(0.65))
                            .lineLimit(1)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .padding(10)
            }
        }
    }
}

// MARK: - 11. Target Radar Widget

private struct TargetRadarWidget: View {
    let style: LiveOSStyle
    let label: String
    let accuracy: Int
    let tag: String
    let triggerKey: Int

    @State private var spin = false

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text("RANGE")
                    .font(.system(size: 10, weight: .bold, design: .rounded))
                    .tracking(0.8)
                    .foregroundColor(style.secondaryText)
                Spacer()
                Text("locked")
                    .font(.system(size: 9.5, weight: .bold))
                    .foregroundColor(Color(hex: 0xFF453A))
            }

            HStack(spacing: 16) {
                ZStack {
                    Circle()
                        .stroke(style.secondaryText.opacity(0.35), lineWidth: 1.5)
                        .frame(width: 72, height: 72)
                    Circle()
                        .stroke(Color(hex: 0xFF453A).opacity(0.75), lineWidth: 1.5)
                        .frame(width: 44, height: 44)
                    Rectangle()
                        .fill(style.secondaryText.opacity(0.35))
                        .frame(width: 82, height: 1)
                    Rectangle()
                        .fill(style.secondaryText.opacity(0.35))
                        .frame(width: 1, height: 82)
                    Circle()
                        .fill(Color(hex: 0xFF453A))
                        .frame(width: 8, height: 8)
                        .shadow(color: Color(hex: 0xFF453A), radius: 6)
                }
                .rotationEffect(.degrees(spin ? 360 : 0))

                VStack(alignment: .leading, spacing: 2) {
                    Text(label)
                        .font(.system(size: 11, weight: .medium))
                        .foregroundColor(style.secondaryText)
                    Text("\(accuracy)%")
                        .font(.system(size: 32, weight: .heavy, design: .rounded))
                        .foregroundColor(style.primaryText)
                    HStack(spacing: 4) {
                        Image(systemName: "scope")
                            .font(.system(size: 10, weight: .bold))
                        Text(tag)
                            .font(.system(size: 11, weight: .bold))
                    }
                    .foregroundColor(Color(hex: 0xFF453A))
                }
                Spacer()
            }
            Spacer(minLength: 0)
        }
        .onAppear {
            withAnimation(.linear(duration: 8).repeatForever(autoreverses: false)) {
                spin = true
            }
        }
        .id(triggerKey)
    }
}

// MARK: - 12. Trade Offer Widget

private struct TradeOfferWidget: View {
    let style: LiveOSStyle
    let giveEmoji: String
    let giveLabel: String
    let getEmoji: String
    let getLabel: String
    let triggerKey: Int

    @State private var accepted = false

    var body: some View {
        VStack(spacing: 8) {
            HStack {
                Text("Trade offer")
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundColor(style.primaryText)
                Spacer()
                Text(accepted ? "accepted" : "pending")
                    .font(.system(size: 9.5, weight: .bold))
                    .foregroundColor(accepted ? Color(hex: 0x30D158) : Color(hex: 0xBF5AF2))
            }

            HStack(spacing: 10) {
                tradeBox(heading: "YOU GIVE", emoji: giveEmoji, label: giveLabel, tint: Color(hex: 0xFF453A))
                Image(systemName: "arrow.left.arrow.right")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundColor(style.secondaryText)
                tradeBox(heading: "YOU GET", emoji: getEmoji, label: getLabel, tint: Color(hex: 0x30D158))
            }

            Capsule()
                .fill(accepted ? Color(hex: 0x30D158) : style.trackFill)
                .frame(height: 24)
                .overlay(
                    Text(accepted ? "✓ Fair trade" : "Accept?")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundColor(accepted ? .white : style.primaryText)
                )
        }
        .onAppear {
            accepted = false
            withAnimation(.spring(response: 0.45, dampingFraction: 0.72).delay(0.45)) {
                accepted = true
            }
        }
        .id(triggerKey)
    }

    private func tradeBox(heading: String, emoji: String, label: String, tint: Color) -> some View {
        VStack(spacing: 2) {
            Text(heading)
                .font(.system(size: 8, weight: .bold))
                .foregroundColor(tint)
            Text(emoji)
                .font(.system(size: 20))
            Text(label)
                .font(.system(size: 10, weight: .bold))
                .foregroundColor(style.primaryText)
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 6)
        .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(tint.opacity(0.14)))
    }
}

// MARK: - 13. Apple Weather Widget (Upgraded)

private struct WeatherWidget: View {
    let style: LiveOSStyle
    let condition: String
    let temp: String
    let detail: String
    let symbol: String
    let high: String
    let low: String

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                HStack(spacing: 5) {
                    Image(systemName: symbol)
                        .font(.system(size: 11, weight: .bold))
                        .foregroundColor(.white)
                    Text("Weather")
                        .font(.system(size: 11.5, weight: .semibold))
                        .foregroundColor(.white)
                }
                Spacer()
                Text(condition)
                    .font(.system(size: 10, weight: .bold))
                    .foregroundColor(.white.opacity(0.92))
            }

            HStack(alignment: .center, spacing: 10) {
                Text(temp)
                    .font(.system(size: 38, weight: .bold, design: .rounded))
                    .foregroundColor(.white)
                Spacer()
                Image(systemName: symbol)
                    .symbolRenderingMode(.multicolor)
                    .font(.system(size: 36))
            }

            Spacer(minLength: 0)

            HStack {
                Text("H:\(high)  L:\(low)")
                    .font(.system(size: 10.5, weight: .semibold, design: .rounded))
                    .foregroundColor(.white.opacity(0.9))
                Spacer()
                HStack(spacing: 10) {
                    ForEach(["Now", "1h", "2h"], id: \.self) { label in
                        VStack(spacing: 1) {
                            Text(label)
                                .font(.system(size: 8.5, weight: .medium))
                                .foregroundColor(.white.opacity(0.75))
                            Image(systemName: symbol)
                                .font(.system(size: 10))
                                .foregroundColor(.white)
                        }
                    }
                }
            }
        }
        .padding(11)
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: weatherGradient(for: condition),
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
        )
    }

    private func weatherGradient(for cond: String) -> [Color] {
        switch cond {
        case "Sunny": return [Color(hex: 0x2B82E6), Color(hex: 0x62B6FF)]
        case "Heavy Rain": return [Color(hex: 0x1B2B45), Color(hex: 0x3D5A80)]
        case "Frosty": return [Color(hex: 0x2E4E6E), Color(hex: 0x7BAFD4)]
        case "Cloudy": return [Color(hex: 0x3E4E60), Color(hex: 0x6E8196)]
        default: return [Color(hex: 0x14162E), Color(hex: 0x362C6B)]
        }
    }
}

// MARK: - 14. Heart / Pulse Widget

private struct HeartPulseWidget: View {
    let style: LiveOSStyle
    let mood: String
    let bpm: Int
    let detail: String
    let songTime: TimeInterval

    var body: some View {
        let beatScale: CGFloat = 1.0 + 0.14 * CGFloat(max(0, sin(songTime * (Double(bpm) / 60.0) * .pi * 2.0)))
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                HStack(spacing: 5) {
                    Image(systemName: "heart.fill")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundColor(Color(hex: 0xFF375F))
                        .scaleEffect(beatScale)
                    Text("Heart")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundColor(style.primaryText)
                }
                Spacer()
                Text(mood)
                    .font(.system(size: 10.5, weight: .bold))
                    .foregroundColor(Color(hex: 0xFF375F))
            }

            Spacer(minLength: 0)

            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text("\(bpm)")
                    .font(.system(size: 42, weight: .heavy, design: .rounded))
                    .foregroundColor(style.primaryText)
                Text("BPM")
                    .font(.system(size: 14, weight: .bold, design: .rounded))
                    .foregroundColor(Color(hex: 0xFF375F))
                Spacer()
            }

            Text(detail)
                .font(.system(size: 10.5, weight: .medium))
                .foregroundColor(style.secondaryText)
        }
    }
}

// MARK: - 15. Odometer Widget

private struct OdometerWidget: View {
    let style: LiveOSStyle
    let title: String
    let miles: Int
    let tag: String
    let songTime: TimeInterval
    let isPlaying: Bool

    var body: some View {
        let liveMiles = miles + (isPlaying ? Int(songTime * 14) : 0)
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(title)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundColor(style.primaryText)
                Spacer()
                Text(tag)
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundColor(style.secondaryText)
            }

            Spacer(minLength: 0)

            HStack(spacing: 14) {
                Text("🛞")
                    .font(.system(size: 42))
                    .rotationEffect(.degrees(isPlaying ? (songTime * 180).truncatingRemainder(dividingBy: 360) : 0))
                VStack(alignment: .leading, spacing: 2) {
                    Text(NumberFormatter.localizedString(from: NSNumber(value: liveMiles), number: .decimal))
                        .font(.system(size: 28, weight: .heavy, design: .rounded))
                        .foregroundColor(style.primaryText)
                        .monospacedDigit()
                    Text("miles and counting")
                        .font(.system(size: 10.5, weight: .medium))
                        .foregroundColor(style.secondaryText)
                }
                Spacer()
            }

            Spacer(minLength: 0)
        }
    }
}

// MARK: - 16. Growth Sprout Widget

private struct GrowthWidget: View {
    let style: LiveOSStyle
    let title: String
    let heightLabel: String
    let detail: String
    let triggerKey: Int

    @State private var sproutScale: CGFloat = 0.25

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                HStack(spacing: 5) {
                    Image(systemName: "leaf.fill")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundColor(Color(hex: 0x30D158))
                    Text(title)
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundColor(style.primaryText)
                }
                Spacer()
                Text(heightLabel)
                    .font(.system(size: 10.5, weight: .bold, design: .rounded))
                    .foregroundColor(Color(hex: 0x30D158))
            }

            Spacer(minLength: 0)

            ZStack(alignment: .bottom) {
                Ellipse()
                    .fill(Color(hex: 0x8B5E34, opacity: 0.72))
                    .frame(width: 96, height: 18)
                Text("🌳")
                    .font(.system(size: 48))
                    .scaleEffect(sproutScale, anchor: .bottom)
                    .offset(y: -8)
            }
            .frame(maxWidth: .infinity)

            Text(detail)
                .font(.system(size: 10, weight: .medium))
                .foregroundColor(style.secondaryText)
        }
        .onAppear {
            sproutScale = 0.25
            withAnimation(.spring(response: 0.75, dampingFraction: 0.62)) {
                sproutScale = 1.0
            }
        }
        .id(triggerKey)
    }
}

// MARK: - 17. Apple Wallet Widget

private struct AppleWalletWidget: View {
    let style: LiveOSStyle
    let cardTitle: String
    let balance: String
    let merchant: String
    let amount: String
    let triggerKey: Int

    @State private var cardSlide: CGFloat = 24
    @State private var showPaid = false

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                HStack(spacing: 5) {
                    Image(systemName: "creditcard.fill")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundColor(style.primaryText)
                    Text("Wallet")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundColor(style.primaryText)
                }
                Spacer()
                Text(showPaid ? "✓ Paid" : "Apple Pay")
                    .font(.system(size: 9.5, weight: .bold))
                    .foregroundColor(showPaid ? Color(hex: 0x30D158) : style.secondaryText)
            }

            // Titanium / iridescent Apple Cash card visual
            ZStack(alignment: .bottomLeading) {
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(
                        cardTitle == "Apple Card"
                            ? LinearGradient(
                                colors: [Color(hex: 0xE8EAF0), Color(hex: 0xD2C8F0), Color(hex: 0xF7D7B5)],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                            : LinearGradient(
                                colors: [Color(hex: 0x16181F), Color(hex: 0x1F2E28), Color(hex: 0x101318)],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .strokeBorder(Color.white.opacity(0.28), lineWidth: 1)
                    )

                VStack(alignment: .leading, spacing: 4) {
                    HStack {
                        HStack(spacing: 3) {
                            Image(systemName: "apple.logo")
                                .font(.system(size: 11, weight: .semibold))
                            Text(cardTitle == "Apple Card" ? "Card" : "Cash")
                                .font(.system(size: 12, weight: .bold))
                        }
                        Spacer()
                        Image(systemName: "wave.3.right")
                            .font(.system(size: 11, weight: .semibold))
                    }
                    .foregroundColor(cardTitle == "Apple Card" ? Color.black.opacity(0.75) : .white.opacity(0.9))

                    Spacer()

                    HStack(alignment: .bottom) {
                        Text(balance)
                            .font(.system(size: 17, weight: .heavy, design: .rounded))
                            .foregroundColor(cardTitle == "Apple Card" ? Color.black.opacity(0.85) : .white)
                            .monospacedDigit()
                        Spacer()
                        Text(amount)
                            .font(.system(size: 10.5, weight: .bold, design: .rounded))
                            .foregroundColor(Color(hex: 0x30D158))
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(Capsule().fill(Color.black.opacity(0.45)))
                    }
                }
                .padding(10)
            }
            .frame(height: 76)
            .offset(y: cardSlide)

            HStack {
                Text(merchant)
                    .font(.system(size: 10.5, weight: .semibold))
                    .foregroundColor(style.primaryText)
                Spacer()
                Text("now")
                    .font(.system(size: 9.5))
                    .foregroundColor(style.secondaryText)
            }
        }
        .onAppear {
            cardSlide = 20
            showPaid = false
            withAnimation(.spring(response: 0.55, dampingFraction: 0.74)) {
                cardSlide = 0
            }
            withAnimation(.spring(response: 0.4, dampingFraction: 0.7).delay(0.45)) {
                showPaid = true
            }
        }
        .id(triggerKey)
    }
}

// MARK: - 18. Siri Widget + Floating Top Siri Pop-up

private struct SiriWidget: View {
    let style: LiveOSStyle
    let query: String
    let reply: String
    let songTime: TimeInterval
    let triggerKey: Int

    @State private var typedCount: Int = 0

    var body: some View {
        let shown = String(query.prefix(max(0, min(query.count, typedCount))))
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                SiriGlowingOrb(size: 26, songTime: songTime)
                Text("Siri")
                    .font(.system(size: 12.5, weight: .bold))
                    .foregroundColor(style.primaryText)
                Spacer()
                Text(reply)
                    .font(.system(size: 9.5, weight: .semibold))
                    .foregroundColor(Color(hex: 0xBF5AF2))
                    .lineLimit(1)
            }

            Spacer(minLength: 0)

            Text("\"\(shown)\(typedCount < query.count ? "|" : "")\"")
                .font(.system(size: 14, weight: .bold))
                .foregroundColor(style.primaryText)
                .lineLimit(2)

            Spacer(minLength: 0)

            Capsule()
                .fill(
                    LinearGradient(
                        colors: [Color(hex: 0x5AC8FA), Color(hex: 0xBF5AF2), Color(hex: 0xFF375F)],
                        startPoint: .leading,
                        endPoint: .trailing
                    )
                )
                .frame(height: 3.5)
                .opacity(0.85)
        }
        .onAppear {
            typedCount = 0
            Task { @MainActor in
                for i in 1...max(1, query.count) {
                    try? await Task.sleep(nanoseconds: 28_000_000)
                    typedCount = i
                }
            }
        }
        .id(triggerKey)
    }
}

struct SiriGlowingOrb: View {
    let size: CGFloat
    let songTime: TimeInterval

    var body: some View {
        ZStack {
            Circle()
                .fill(
                    AngularGradient(
                        gradient: Gradient(colors: [
                            Color(hex: 0x5AC8FA),
                            Color(hex: 0xBF5AF2),
                            Color(hex: 0xFF375F),
                            Color(hex: 0x30D158),
                            Color(hex: 0x5AC8FA)
                        ]),
                        center: .center,
                        angle: .degrees((songTime * 110).truncatingRemainder(dividingBy: 360))
                    )
                )
                .frame(width: size, height: size)
                .blur(radius: size * 0.14)
            Circle()
                .fill(
                    RadialGradient(
                        colors: [Color.white.opacity(0.92), Color(hex: 0xBF5AF2).opacity(0.35), Color.clear],
                        center: .center,
                        startRadius: 1,
                        endRadius: size * 0.45
                    )
                )
                .frame(width: size * 0.85, height: size * 0.85)
        }
        .shadow(color: Color(hex: 0xBF5AF2).opacity(0.7), radius: 10)
    }
}

struct SiriTopPopupBanner: View {
    let event: SiriPopupEvent
    let style: LiveOSStyle
    let songTime: TimeInterval
    let triggerID: Int

    @State private var typedCount: Int = 0

    var body: some View {
        let shown = String(event.promptText.prefix(max(0, min(event.promptText.count, typedCount))))
        HStack(spacing: 12) {
            SiriGlowingOrb(size: 32, songTime: songTime)

            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text("ASK SIRI")
                        .font(.system(size: 9, weight: .bold, design: .rounded))
                        .tracking(0.8)
                        .foregroundColor(Color(hex: 0xC678FF))
                    Text("· \(event.responseHint)")
                        .font(.system(size: 9.5, weight: .medium))
                        .foregroundColor(style.secondaryText)
                        .lineLimit(1)
                }
                Text("\(shown)\(typedCount < event.promptText.count ? "▎" : "")")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundColor(style.primaryText)
                    .lineLimit(1)
            }

            Spacer(minLength: 8)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .frame(minWidth: 320, maxWidth: 460)
        .background(
            ZStack {
                Capsule()
                    .fill(style.isDark ? .ultraThinMaterial : .regularMaterial)
                Capsule()
                    .fill(style.isDark ? Color.black.opacity(0.45) : Color.white.opacity(0.72))
            }
        )
        .overlay(
            Capsule()
                .strokeBorder(
                    AngularGradient(
                        gradient: Gradient(colors: [
                            Color(hex: 0x5AC8FA),
                            Color(hex: 0xBF5AF2),
                            Color(hex: 0xFF375F),
                            Color(hex: 0x5AC8FA)
                        ]),
                        center: .center,
                        angle: .degrees((songTime * 95).truncatingRemainder(dividingBy: 360))
                    ),
                    lineWidth: 1.6
                )
        )
        .shadow(color: Color(hex: 0xBF5AF2).opacity(0.35), radius: 22, y: 8)
        .onAppear {
            typedCount = 0
            let full = event.promptText
            Task { @MainActor in
                for i in 1...max(1, full.count) {
                    try? await Task.sleep(nanoseconds: 26_000_000)
                    typedCount = i
                }
            }
        }
        .id(triggerID)
    }
}

// MARK: - 19. Phone / FaceTime Call Widget (Incoming, Outgoing, Missed)

private struct PhoneCallWidget: View {
    let style: LiveOSStyle
    let contact: String
    let subtitle: String
    let direction: PhoneCallDirection
    let triggerKey: Int

    @State private var ringPulse = false

    var body: some View {
        let accent: Color = {
            switch direction {
            case .incoming: return Color(hex: 0x30D158)
            case .outgoing: return Color(hex: 0x0A84FF)
            case .missed: return Color(hex: 0xFF453A)
            }
        }()

        let badgeLabel: String = {
            switch direction {
            case .incoming: return "INCOMING"
            case .outgoing: return "OUTGOING"
            case .missed: return "MISSED"
            }
        }()

        VStack(spacing: 9) {
            HStack(spacing: 10) {
                Circle()
                    .fill(LinearGradient(colors: [accent, accent.opacity(0.55)], startPoint: .topLeading, endPoint: .bottomTrailing))
                    .frame(width: 38, height: 38)
                    .overlay(
                        Image(systemName: direction == .outgoing ? "phone.arrow.up.right.fill" : (direction == .missed ? "phone.arrow.down.left.fill" : "phone.fill"))
                            .font(.system(size: 15, weight: .bold))
                            .foregroundColor(.white)
                    )
                    .scaleEffect(direction != .missed && ringPulse ? 1.07 : 0.96)

                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 5) {
                        Text(badgeLabel)
                            .font(.system(size: 8.5, weight: .bold, design: .rounded))
                            .tracking(0.6)
                            .foregroundColor(accent)
                    }
                    Text(contact)
                        .font(.system(size: 16, weight: .bold))
                        .foregroundColor(style.primaryText)
                        .lineLimit(1)
                    Text(subtitle)
                        .font(.system(size: 10.5, weight: .medium))
                        .foregroundColor(style.secondaryText)
                        .lineLimit(1)
                }
                Spacer()
            }

            Spacer(minLength: 0)

            switch direction {
            case .incoming:
                HStack(spacing: 28) {
                    Circle()
                        .fill(Color(hex: 0xFF453A))
                        .frame(width: 40, height: 40)
                        .overlay(Image(systemName: "phone.down.fill").font(.system(size: 15, weight: .bold)).foregroundColor(.white))
                    Circle()
                        .fill(Color(hex: 0x30D158))
                        .frame(width: 40, height: 40)
                        .overlay(Image(systemName: "phone.fill").font(.system(size: 15, weight: .bold)).foregroundColor(.white))
                        .scaleEffect(ringPulse ? 1.08 : 0.95)
                }

            case .outgoing:
                HStack(spacing: 16) {
                    callControlPill(icon: "mic.slash.fill")
                    callControlPill(icon: "circle.grid.3x3.fill")
                    callControlPill(icon: "speaker.wave.2.fill")
                    Circle()
                        .fill(Color(hex: 0xFF453A))
                        .frame(width: 38, height: 38)
                        .overlay(Image(systemName: "phone.down.fill").font(.system(size: 14, weight: .bold)).foregroundColor(.white))
                }

            case .missed:
                HStack {
                    Capsule()
                        .fill(Color(hex: 0x30D158, opacity: 0.20))
                        .frame(height: 30)
                        .overlay(
                            HStack(spacing: 6) {
                                Image(systemName: "phone.fill")
                                    .font(.system(size: 11, weight: .bold))
                                Text("Call Back")
                                    .font(.system(size: 11.5, weight: .bold))
                            }
                            .foregroundColor(Color(hex: 0x30D158))
                        )
                }
            }
        }
        .onAppear {
            withAnimation(.easeInOut(duration: 0.75).repeatForever(autoreverses: true)) {
                ringPulse = true
            }
        }
        .id(triggerKey)
    }

    private func callControlPill(icon: String) -> some View {
        Circle()
            .fill(style.trackFill)
            .frame(width: 36, height: 36)
            .overlay(
                Image(systemName: icon)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundColor(style.primaryText)
            )
    }
}

// MARK: - 20. Clock / Alarm / Countdown Timer Widget

private struct ClockAlarmWidget: View {
    let style: LiveOSStyle
    let timeLabel: String
    let label: String
    let mode: ClockMode
    let songTime: TimeInterval

    var body: some View {
        let iconName: String = mode == .countdown ? "timer" : (mode == .alarm ? "alarm.fill" : "clock.fill")
        let titleText: String = mode == .countdown ? "Timer" : (mode == .alarm ? "Alarm" : "Clock")
        let tagText: String = mode == .countdown ? "running low" : (mode == .alarm ? "ringing" : "live")

        VStack(alignment: .leading, spacing: 8) {
            HStack {
                HStack(spacing: 5) {
                    Image(systemName: iconName)
                        .font(.system(size: 11, weight: .bold))
                        .foregroundColor(Color(hex: 0xFF9F0A))
                        .rotationEffect(.degrees(mode == .alarm ? sin(songTime * 18) * 10 : 0))
                    Text(titleText)
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundColor(style.primaryText)
                }
                Spacer()
                Text(tagText)
                    .font(.system(size: 9.5, weight: .bold))
                    .foregroundColor(Color(hex: 0xFF9F0A))
            }

            Spacer(minLength: 0)

            Text(timeLabel)
                .font(.system(size: 36, weight: .heavy, design: .rounded))
                .foregroundColor(style.primaryText)
                .monospacedDigit()

            Text(label)
                .font(.system(size: 11, weight: .medium))
                .foregroundColor(style.secondaryText)
                .lineLimit(1)
        }
    }
}

// MARK: - 21. Battery Widget

private struct BatteryWidget: View {
    let style: LiveOSStyle
    let percent: Int
    let isCharging: Bool
    let detail: String
    let triggerKey: Int

    @State private var fillLevel: CGFloat = 0.2

    var body: some View {
        let tint = percent <= 20 ? Color(hex: 0xFF453A) : Color(hex: 0x30D158)
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("Battery")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundColor(style.primaryText)
                Spacer()
                Text(detail)
                    .font(.system(size: 9.5, weight: .bold))
                    .foregroundColor(tint)
            }

            Spacer(minLength: 0)

            HStack(spacing: 14) {
                ZStack {
                    Circle()
                        .stroke(style.trackFill, lineWidth: 7)
                        .frame(width: 64, height: 64)
                    Circle()
                        .trim(from: 0, to: fillLevel)
                        .stroke(tint, style: StrokeStyle(lineWidth: 7, lineCap: .round))
                        .rotationEffect(.degrees(-90))
                        .frame(width: 64, height: 64)
                    Image(systemName: isCharging ? "bolt.fill" : "battery.25percent")
                        .font(.system(size: 20, weight: .bold))
                        .foregroundColor(tint)
                }

                VStack(alignment: .leading, spacing: 2) {
                    Text("\(percent)%")
                        .font(.system(size: 32, weight: .heavy, design: .rounded))
                        .foregroundColor(style.primaryText)
                    Text(isCharging ? "Charging" : "Running low")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundColor(style.secondaryText)
                }
                Spacer()
            }

            Spacer(minLength: 0)
        }
        .onAppear {
            fillLevel = 0.08
            withAnimation(.spring(response: 0.9, dampingFraction: 0.78)) {
                fillLevel = CGFloat(percent) / 100.0
            }
        }
        .id(triggerKey)
    }
}

// MARK: - 22. Camera Viewfinder Widget

private struct CameraWidget: View {
    let style: LiveOSStyle
    let mode: String
    let caption: String
    let songTime: TimeInterval

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 13, style: .continuous)
                .fill(Color.black.opacity(0.68))

            VStack {
                HStack {
                    Text(mode)
                        .font(.system(size: 9.5, weight: .bold, design: .monospaced))
                        .foregroundColor(Color(hex: 0xFFD60A))
                    Spacer()
                    Image(systemName: "bolt.fill")
                        .font(.system(size: 11))
                        .foregroundColor(Color(hex: 0xFFD60A))
                }
                Spacer()
                ZStack {
                    RoundedRectangle(cornerRadius: 6)
                        .stroke(Color(hex: 0xFFD60A), lineWidth: 1.5)
                        .frame(width: 44, height: 44)
                        .scaleEffect(1.0 + 0.06 * sin(songTime * 4.0))
                    Circle()
                        .fill(Color.white.opacity(0.9))
                        .frame(width: 6, height: 6)
                }
                Spacer()
                HStack {
                    Text(caption)
                        .font(.system(size: 10, weight: .medium))
                        .foregroundColor(.white.opacity(0.8))
                        .lineLimit(1)
                    Spacer()
                    Circle()
                        .stroke(Color.white, lineWidth: 2)
                        .frame(width: 24, height: 24)
                        .overlay(Circle().fill(Color.white).frame(width: 18, height: 18))
                }
            }
            .padding(10)
        }
    }
}

// MARK: - 23. Calendar Widget

private struct CalendarWidget: View {
    let style: LiveOSStyle
    let month: String
    let day: String
    let eventTitle: String
    let subtitle: String

    var body: some View {
        HStack(spacing: 14) {
            VStack(spacing: 0) {
                Text(month)
                    .font(.system(size: 11, weight: .bold))
                    .foregroundColor(.white)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 5)
                    .background(Color(hex: 0xFF453A))
                Text(day)
                    .font(.system(size: 36, weight: .bold, design: .rounded))
                    .foregroundColor(Color(red: 0.1, green: 0.1, blue: 0.14))
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(Color.white.opacity(0.94))
            }
            .frame(width: 78, height: 84)
            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))

            VStack(alignment: .leading, spacing: 4) {
                Text("CALENDAR")
                    .font(.system(size: 9, weight: .bold, design: .rounded))
                    .tracking(0.6)
                    .foregroundColor(Color(hex: 0xFF453A))
                Text(eventTitle)
                    .font(.system(size: 16, weight: .bold))
                    .foregroundColor(style.primaryText)
                    .lineLimit(1)
                Text(subtitle)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundColor(style.secondaryText)
                    .lineLimit(2)
            }
            Spacer()
        }
    }
}

// MARK: - 24. Fitness Activity Rings Widget

private struct FitnessRingsWidget: View {
    let style: LiveOSStyle
    let move: Double
    let exercise: Double
    let stand: Double
    let label: String
    let triggerKey: Int

    @State private var p: CGFloat = 0.05

    var body: some View {
        HStack(spacing: 16) {
            ZStack {
                ring(size: 86, progress: move * p, color: Color(hex: 0xFA114F))
                ring(size: 64, progress: exercise * p, color: Color(hex: 0x92E82A))
                ring(size: 42, progress: stand * p, color: Color(hex: 0x00F5EA))
            }
            .frame(width: 92, height: 92)

            VStack(alignment: .leading, spacing: 5) {
                Text("ACTIVITY")
                    .font(.system(size: 9.5, weight: .bold))
                    .foregroundColor(style.secondaryText)
                Text("Move · \(Int(move * 100))%")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundColor(Color(hex: 0xFA114F))
                Text("Exercise · \(Int(exercise * 100))%")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundColor(Color(hex: 0x92E82A))
                Text("Stand · \(Int(stand * 100))%")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundColor(Color(hex: 0x00F5EA))
            }
            Spacer()
        }
        .onAppear {
            p = 0.08
            withAnimation(.spring(response: 1.0, dampingFraction: 0.78)) {
                p = 1.0
            }
        }
        .id(triggerKey)
    }

    private func ring(size: CGFloat, progress: Double, color: Color) -> some View {
        ZStack {
            Circle()
                .stroke(color.opacity(0.22), lineWidth: 8)
                .frame(width: size, height: size)
            Circle()
                .trim(from: 0, to: min(1.0, progress))
                .stroke(color, style: StrokeStyle(lineWidth: 8, lineCap: .round))
                .rotationEffect(.degrees(-90))
                .frame(width: size, height: size)
        }
    }
}

// MARK: - 25. Focus / Do Not Disturb Widget

private struct FocusWidget: View {
    let style: LiveOSStyle
    let modeName: String
    let detail: String
    let triggerKey: Int

    @State private var glow = false

    var body: some View {
        HStack(spacing: 14) {
            ZStack {
                Circle()
                    .fill(Color(hex: 0xBF5AF2, opacity: glow ? 0.34 : 0.18))
                    .frame(width: 64, height: 64)
                Image(systemName: "moon.fill")
                    .font(.system(size: 28, weight: .bold))
                    .foregroundColor(Color(hex: 0xBF5AF2))
            }
            VStack(alignment: .leading, spacing: 3) {
                Text("FOCUS · ON")
                    .font(.system(size: 9.5, weight: .bold, design: .rounded))
                    .tracking(0.6)
                    .foregroundColor(Color(hex: 0xBF5AF2))
                Text(modeName)
                    .font(.system(size: 16, weight: .bold))
                    .foregroundColor(style.primaryText)
                Text(detail)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundColor(style.secondaryText)
            }
            Spacer()
        }
        .onAppear {
            withAnimation(.easeInOut(duration: 1.2).repeatForever(autoreverses: true)) {
                glow = true
            }
        }
        .id(triggerKey)
    }
}

// MARK: - 26. Google Search Bar & Spotlight Search Widget

private struct SpotlightWidget: View {
    let style: LiveOSStyle
    let query: String
    let resultHint: String
    let isGoogle: Bool
    let triggerKey: Int

    @State private var typed = 0

    var body: some View {
        let shown = String(query.prefix(max(0, min(query.count, typed))))
        let doneTyping = typed >= query.count

        VStack(alignment: .leading, spacing: 9) {
            if isGoogle {
                // Authentic Google Search Bar header
                HStack(spacing: 5) {
                    HStack(spacing: 0.5) {
                        Text("G").foregroundColor(Color(hex: 0x4285F4))
                        Text("o").foregroundColor(Color(hex: 0xEA4335))
                        Text("o").foregroundColor(Color(hex: 0xFBBC05))
                        Text("g").foregroundColor(Color(hex: 0x4285F4))
                        Text("l").foregroundColor(Color(hex: 0x34A853))
                        Text("e").foregroundColor(Color(hex: 0xEA4335))
                    }
                    .font(.system(size: 12.5, weight: .heavy, design: .rounded))

                    Spacer()

                    Text(doneTyping ? "Top Result" : "Searching…")
                        .font(.system(size: 9, weight: .bold, design: .rounded))
                        .foregroundColor(Color(hex: 0x4285F4))
                        .padding(.horizontal, 7)
                        .padding(.vertical, 2)
                        .background(Capsule().fill(Color(hex: 0x4285F4).opacity(0.16)))
                }
            }

            // Live character-by-character animated Search Pill
            HStack(spacing: 7) {
                if isGoogle {
                    Text("G")
                        .font(.system(size: 12, weight: .black, design: .rounded))
                        .foregroundColor(Color(hex: 0x4285F4))
                } else {
                    Image(systemName: "magnifyingglass")
                        .font(.system(size: 12.5, weight: .bold))
                        .foregroundColor(style.secondaryText)
                }

                Text("\(shown)\(doneTyping ? "" : "|")")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundColor(style.primaryText)
                    .lineLimit(1)

                Spacer(minLength: 4)

                if isGoogle {
                    Image(systemName: "mic.fill")
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundColor(Color(hex: 0x4285F4))
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8.5)
            .background(
                Capsule()
                    .fill(style.isDark ? Color.white.opacity(0.11) : Color.white.opacity(0.85))
                    .overlay(
                        Capsule()
                            .strokeBorder(
                                isGoogle ? Color(hex: 0x4285F4).opacity(0.40) : style.cardBorder,
                                lineWidth: 1
                            )
                    )
            )

            // Verified Knowledge / Top Hit Result Row
            HStack(spacing: 9) {
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill((isGoogle ? Color(hex: 0x4285F4) : Color(hex: 0x0A84FF)).opacity(0.20))
                    .frame(width: 30, height: 30)
                    .overlay(
                        Image(systemName: isGoogle ? "checkmark.seal.fill" : "magnifyingglass")
                            .font(.system(size: 13, weight: .bold))
                            .foregroundColor(isGoogle ? Color(hex: 0x4285F4) : Color(hex: 0x0A84FF))
                    )
                VStack(alignment: .leading, spacing: 1) {
                    Text(resultHint)
                        .font(.system(size: 12, weight: .bold))
                        .foregroundColor(style.primaryText)
                        .lineLimit(1)
                    Text(isGoogle ? "Verified · Search result" : "Instant match")
                        .font(.system(size: 10, weight: .medium))
                        .foregroundColor(style.secondaryText)
                        .lineLimit(1)
                }
                Spacer()
            }
            .opacity(doneTyping ? 1.0 : 0.45)
            .offset(y: doneTyping ? 0 : 3)
            .animation(.spring(response: 0.35, dampingFraction: 0.78), value: doneTyping)

            Spacer(minLength: 0)
        }
        .onAppear {
            typed = 0
            Task { @MainActor in
                for i in 1...max(1, query.count) {
                    try? await Task.sleep(nanoseconds: 34_000_000)
                    typed = i
                }
            }
        }
        .id(triggerKey)
    }
}

// MARK: - 27. AirDrop Widget

private struct AirDropWidget: View {
    let style: LiveOSStyle
    let sender: String
    let item: String
    let triggerKey: Int

    @State private var pulse = false

    var body: some View {
        HStack(spacing: 14) {
            ZStack {
                Circle()
                    .stroke(Color(hex: 0x0A84FF, opacity: pulse ? 0.15 : 0.65), lineWidth: 2)
                    .frame(width: pulse ? 76 : 36, height: pulse ? 76 : 36)
                Circle()
                    .stroke(Color(hex: 0x0A84FF, opacity: 0.45), lineWidth: 2)
                    .frame(width: 50, height: 50)
                Image(systemName: "airplayaudio")
                    .font(.system(size: 20, weight: .bold))
                    .foregroundColor(Color(hex: 0x0A84FF))
            }
            .frame(width: 78, height: 78)

            VStack(alignment: .leading, spacing: 3) {
                Text("AIRDROP")
                    .font(.system(size: 9.5, weight: .bold, design: .rounded))
                    .foregroundColor(Color(hex: 0x0A84FF))
                Text(sender)
                    .font(.system(size: 15, weight: .bold))
                    .foregroundColor(style.primaryText)
                    .lineLimit(1)
                Text(item)
                    .font(.system(size: 10.5, weight: .medium))
                    .foregroundColor(style.secondaryText)
                    .lineLimit(2)
            }
            Spacer()
        }
        .onAppear {
            withAnimation(.easeOut(duration: 1.1).repeatForever(autoreverses: false)) {
                pulse = true
            }
        }
        .id(triggerKey)
    }
}

// MARK: - 28. Apple Notes Widget

private struct NotesWidget: View {
    let style: LiveOSStyle
    let title: String
    let bodyText: String
    let triggerKey: Int

    @State private var typed = 0

    var body: some View {
        let shown = String(bodyText.prefix(max(0, min(bodyText.count, typed))))
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                HStack(spacing: 5) {
                    Image(systemName: "note.text")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundColor(Color(hex: 0xFFD60A))
                    Text(title)
                        .font(.system(size: 12, weight: .bold))
                        .foregroundColor(style.primaryText)
                }
                Spacer()
                Text("edited now")
                    .font(.system(size: 9.5))
                    .foregroundColor(style.secondaryText)
            }

            Rectangle()
                .fill(Color(hex: 0xFFD60A).opacity(0.45))
                .frame(height: 1)

            Text("\(shown)\(typed < bodyText.count ? "|" : "")")
                .font(.system(size: 13, weight: .medium))
                .foregroundColor(style.primaryText)
                .lineLimit(3)

            Spacer(minLength: 0)
        }
        .onAppear {
            typed = 0
            Task { @MainActor in
                for i in 1...max(1, bodyText.count) {
                    try? await Task.sleep(nanoseconds: 24_000_000)
                    typed = i
                }
            }
        }
        .id(triggerKey)
    }
}

// MARK: - 29. Dining / Shared Meal Widget

private struct DiningWidget: View {
    let style: LiveOSStyle
    let title: String
    let subtitle: String
    let emoji: String

    var body: some View {
        HStack(spacing: 14) {
            ZStack {
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: [Color(hex: 0xFF9F0A, opacity: 0.28), Color(hex: 0xFF6B35, opacity: 0.16)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                    .frame(width: 68, height: 68)
                Text(emoji)
                    .font(.system(size: 34))
            }

            VStack(alignment: .leading, spacing: 3) {
                Text("TABLE")
                    .font(.system(size: 9.5, weight: .bold, design: .rounded))
                    .tracking(0.6)
                    .foregroundColor(Color(hex: 0xFF9F0A))
                Text(title)
                    .font(.system(size: 16, weight: .bold))
                    .foregroundColor(style.primaryText)
                    .lineLimit(1)
                Text(subtitle)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundColor(style.secondaryText)
                    .lineLimit(2)
            }
            Spacer()
        }
    }
}

// MARK: - 30. Love & Heart Eyes Widget (warm, non-clinical!)

private struct LoveWidget: View {
    let style: LiveOSStyle
    let mood: String
    let subtitle: String
    let emoji: String
    let isHeartbreak: Bool
    let songTime: TimeInterval

    var body: some View {
        let tint = isHeartbreak ? Color(hex: 0x8E8E93) : Color(hex: 0xFF375F)
        let floatY = CGFloat(sin(songTime * 2.2) * 3.0)

        HStack(spacing: 14) {
            ZStack {
                Circle()
                    .fill(
                        RadialGradient(
                            colors: [tint.opacity(0.36), tint.opacity(0.06)],
                            center: .center,
                            startRadius: 6,
                            endRadius: 38
                        )
                    )
                    .frame(width: 72, height: 72)
                Text(emoji)
                    .font(.system(size: 36))
                    .offset(y: floatY)
            }

            VStack(alignment: .leading, spacing: 3) {
                Text(isHeartbreak ? "FEELING" : "MOOD")
                    .font(.system(size: 9.5, weight: .bold, design: .rounded))
                    .tracking(0.6)
                    .foregroundColor(tint)
                Text(mood)
                    .font(.system(size: 17, weight: .bold))
                    .foregroundColor(style.primaryText)
                    .lineLimit(1)
                Text(subtitle)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundColor(style.secondaryText)
                    .lineLimit(2)
            }
            Spacer()
        }
    }
}

// MARK: - 31. Vinyl / Studio Widget

private struct VinylWidget: View {
    let style: LiveOSStyle
    let label: String
    let subtitle: String
    let songTime: TimeInterval
    let isPlaying: Bool

    var body: some View {
        HStack(spacing: 14) {
            ZStack {
                Circle()
                    .fill(
                        RadialGradient(
                            colors: [Color(hex: 0x2A2A32), Color(hex: 0x0E0E12)],
                            center: .center,
                            startRadius: 10,
                            endRadius: 38
                        )
                    )
                    .frame(width: 72, height: 72)
                Circle()
                    .strokeBorder(Color.white.opacity(0.10), lineWidth: 1)
                    .frame(width: 54, height: 54)
                Circle()
                    .strokeBorder(Color.white.opacity(0.08), lineWidth: 1)
                    .frame(width: 38, height: 38)
                Circle()
                    .fill(style.accent)
                    .frame(width: 22, height: 22)
                Circle()
                    .fill(Color.black.opacity(0.85))
                    .frame(width: 6, height: 6)
            }
            .rotationEffect(.degrees(isPlaying ? (songTime * 42).truncatingRemainder(dividingBy: 360) : 0))

            VStack(alignment: .leading, spacing: 3) {
                Text("STUDIO · LIVE")
                    .font(.system(size: 9.5, weight: .bold, design: .rounded))
                    .tracking(0.6)
                    .foregroundColor(style.accent)
                Text(label)
                    .font(.system(size: 15, weight: .bold))
                    .foregroundColor(style.primaryText)
                    .lineLimit(1)
                Text(subtitle)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundColor(style.secondaryText)
                    .lineLimit(2)
            }
            Spacer()
        }
    }
}

// MARK: - 32. Fashion / Style Widget

private struct FashionWidget: View {
    let style: LiveOSStyle
    let item: String
    let subtitle: String
    let emoji: String

    var body: some View {
        HStack(spacing: 14) {
            ZStack {
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .fill(Color(hex: 0xFFD60A, opacity: 0.16))
                    .frame(width: 68, height: 68)
                Text(emoji)
                    .font(.system(size: 34))
            }

            VStack(alignment: .leading, spacing: 3) {
                Text("STYLE")
                    .font(.system(size: 9.5, weight: .bold, design: .rounded))
                    .tracking(0.6)
                    .foregroundColor(Color(hex: 0xFFD60A))
                Text(item)
                    .font(.system(size: 16, weight: .bold))
                    .foregroundColor(style.primaryText)
                    .lineLimit(1)
                Text(subtitle)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundColor(style.secondaryText)
                    .lineLimit(2)
            }
            Spacer()
        }
    }
}

// MARK: - 33. Social Feed / Scrolling Feed Widget (Follow, Like/Thumbs Up, Block, Viral)

private struct SocialFeedWidget: View {
    let style: LiveOSStyle
    let handle: String
    let caption: String
    let metric: String
    let mode: SocialFeedMode
    let songTime: TimeInterval
    let triggerKey: Int

    @State private var actionTriggered = false
    @State private var scrollOffset: CGFloat = 0

    var body: some View {
        switch mode {
        case .follow:
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 10) {
                    Circle()
                        .fill(LinearGradient(colors: [Color(hex: 0xBF5AF2), Color(hex: 0x5AC8FA)], startPoint: .topLeading, endPoint: .bottomTrailing))
                        .frame(width: 40, height: 40)
                        .overlay(Text(String(handle.dropFirst().prefix(1)).uppercased()).font(.system(size: 16, weight: .bold)).foregroundColor(.white))
                    VStack(alignment: .leading, spacing: 2) {
                        HStack(spacing: 4) {
                            Text(handle)
                                .font(.system(size: 13.5, weight: .bold))
                                .foregroundColor(style.primaryText)
                                .lineLimit(1)
                            Image(systemName: "checkmark.seal.fill")
                                .font(.system(size: 11))
                                .foregroundColor(Color(hex: 0x0A84FF))
                        }
                        Text(caption)
                            .font(.system(size: 10.5, weight: .medium))
                            .foregroundColor(style.secondaryText)
                            .lineLimit(1)
                    }
                    Spacer()
                }

                Spacer(minLength: 0)

                HStack(spacing: 8) {
                    Capsule()
                        .fill(actionTriggered ? style.trackFill : Color(hex: 0x0A84FF))
                        .frame(height: 32)
                        .overlay(
                            HStack(spacing: 5) {
                                Image(systemName: actionTriggered ? "checkmark" : "plus")
                                    .font(.system(size: 11, weight: .bold))
                                Text(actionTriggered ? "Following" : "Follow")
                                    .font(.system(size: 12, weight: .bold))
                            }
                            .foregroundColor(actionTriggered ? style.primaryText : .white)
                        )
                        .scaleEffect(actionTriggered ? 1.0 : 1.03)
                }
            }
            .onAppear {
                actionTriggered = false
                withAnimation(.spring(response: 0.45, dampingFraction: 0.72).delay(0.45)) {
                    actionTriggered = true
                }
            }
            .id(triggerKey)

        case .like, .viral:
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    HStack(spacing: 5) {
                        Image(systemName: mode == .viral ? "flame.fill" : "hand.thumbsup.fill")
                            .font(.system(size: 11, weight: .bold))
                            .foregroundColor(mode == .viral ? Color(hex: 0xFF375F) : Color(hex: 0x0A84FF))
                        Text(mode == .viral ? "Trending Feed" : "Feed")
                            .font(.system(size: 11.5, weight: .bold))
                            .foregroundColor(style.primaryText)
                    }
                    Spacer()
                    Text(metric)
                        .font(.system(size: 10, weight: .bold, design: .rounded))
                        .foregroundColor(mode == .viral ? Color(hex: 0xFF375F) : Color(hex: 0x0A84FF))
                }

                // Smoothly scrolling mini feed of 2 cards
                VStack(spacing: 6) {
                    miniFeedPost(author: handle, text: caption, liked: actionTriggered, isViral: mode == .viral)
                    miniFeedPost(author: "@live", text: "Just dropped · trending now", liked: true, isViral: false)
                        .opacity(0.45)
                }
                .offset(y: scrollOffset)
                .clipped()
            }
            .onAppear {
                actionTriggered = false
                scrollOffset = 14
                withAnimation(.spring(response: 0.55, dampingFraction: 0.82)) {
                    scrollOffset = 0
                }
                withAnimation(.spring(response: 0.36, dampingFraction: 0.60).delay(0.32)) {
                    actionTriggered = true
                }
            }
            .id(triggerKey)

        case .block:
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    HStack(spacing: 5) {
                        Image(systemName: "hand.raised.slash.fill")
                            .font(.system(size: 11, weight: .bold))
                            .foregroundColor(Color(hex: 0xFF453A))
                        Text("Privacy")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundColor(style.primaryText)
                    }
                    Spacer()
                    Text(actionTriggered ? "Blocked" : "Blocking…")
                        .font(.system(size: 9.5, weight: .bold))
                        .foregroundColor(Color(hex: 0xFF453A))
                }

                HStack(spacing: 10) {
                    Circle()
                        .fill(Color(hex: 0xFF453A, opacity: 0.20))
                        .frame(width: 40, height: 40)
                        .overlay(Image(systemName: "person.slash.fill").font(.system(size: 16, weight: .bold)).foregroundColor(Color(hex: 0xFF453A)))
                    VStack(alignment: .leading, spacing: 2) {
                        Text(handle)
                            .font(.system(size: 14, weight: .bold))
                            .foregroundColor(style.primaryText)
                            .strikethrough(actionTriggered, color: Color(hex: 0xFF453A))
                        Text(caption)
                            .font(.system(size: 10.5))
                            .foregroundColor(style.secondaryText)
                            .lineLimit(1)
                    }
                    Spacer()
                }

                Capsule()
                    .fill(Color(hex: 0xFF453A, opacity: actionTriggered ? 0.92 : 0.35))
                    .frame(height: 26)
                    .overlay(
                        Text(actionTriggered ? "🚫 Account Blocked" : "Block User")
                            .font(.system(size: 11, weight: .bold))
                            .foregroundColor(.white)
                    )
            }
            .onAppear {
                actionTriggered = false
                withAnimation(.spring(response: 0.42, dampingFraction: 0.72).delay(0.35)) {
                    actionTriggered = true
                }
            }
            .id(triggerKey)
        }
    }

    private func miniFeedPost(author: String, text: String, liked: Bool, isViral: Bool) -> some View {
        HStack(spacing: 9) {
            VStack(alignment: .leading, spacing: 2) {
                Text(author)
                    .font(.system(size: 10.5, weight: .bold))
                    .foregroundColor(style.primaryText)
                Text(text)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundColor(style.secondaryText)
                    .lineLimit(1)
            }
            Spacer()
            HStack(spacing: 8) {
                Image(systemName: liked ? "heart.fill" : "heart")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundColor(liked ? Color(hex: 0xFF375F) : style.secondaryText)
                    .scaleEffect(liked ? 1.18 : 1.0)
                Image(systemName: liked ? "hand.thumbsup.fill" : "hand.thumbsup")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundColor(liked ? Color(hex: 0x0A84FF) : style.secondaryText)
                    .scaleEffect(liked ? 1.15 : 1.0)
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(isViral ? Color(hex: 0xFF375F, opacity: 0.14) : style.trackFill.opacity(0.65))
        )
    }
}

// MARK: - 34. Arcade / Mini-Game Widget (Hide & Seek, Blessing Shield HP, Scoreboard, Casino)

private struct ArcadeGameWidget: View {
    let style: LiveOSStyle
    let title: String
    let detail: String
    let badge: String
    let mode: ArcadeGameMode
    let triggerKey: Int

    @State private var stage = false

    var body: some View {
        switch mode {
        case .hideAndSeek:
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    HStack(spacing: 5) {
                        Image(systemName: "gamecontroller.fill")
                            .font(.system(size: 11, weight: .bold))
                            .foregroundColor(Color(hex: 0xFFD60A))
                        Text(title)
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundColor(style.primaryText)
                    }
                    Spacer()
                    Text(stage ? "found!" : badge)
                        .font(.system(size: 9.5, weight: .bold))
                        .foregroundColor(stage ? Color(hex: 0xFF453A) : Color(hex: 0xFFD60A))
                }

                HStack(spacing: 12) {
                    ZStack {
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .fill(Color.black.opacity(0.35))
                            .frame(width: 52, height: 52)
                        Text(stage ? "👀" : "🫣")
                            .font(.system(size: 28))
                            .scaleEffect(stage ? 1.15 : 0.96)
                    }
                    VStack(alignment: .leading, spacing: 2) {
                        Text(stage ? "Nowhere to hide" : "Hiding spot")
                            .font(.system(size: 15, weight: .bold))
                            .foregroundColor(style.primaryText)
                        Text(detail)
                            .font(.system(size: 10.5, weight: .medium))
                            .foregroundColor(style.secondaryText)
                            .lineLimit(2)
                    }
                    Spacer()
                }
                Spacer(minLength: 0)
            }
            .onAppear {
                stage = false
                withAnimation(.spring(response: 0.45, dampingFraction: 0.72).delay(0.75)) {
                    stage = true
                }
            }
            .id(triggerKey)

        case .shieldHP:
            VStack(alignment: .leading, spacing: 9) {
                HStack {
                    HStack(spacing: 5) {
                        Image(systemName: "shield.fill")
                            .font(.system(size: 11, weight: .bold))
                            .foregroundColor(Color(hex: 0xFF9F0A))
                        Text(title)
                            .font(.system(size: 11, weight: .bold, design: .rounded))
                            .tracking(0.6)
                            .foregroundColor(style.primaryText)
                    }
                    Spacer()
                    Text(badge)
                        .font(.system(size: 9.5, weight: .bold))
                        .foregroundColor(Color(hex: 0x30D158))
                }

                HStack(spacing: 12) {
                    ZStack {
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .fill(Color(hex: 0xFF9F0A, opacity: 0.18))
                            .frame(width: 48, height: 48)
                        Text("🛡️")
                            .font(.system(size: 26))
                            .scaleEffect(stage ? 1.08 : 0.94)
                    }
                    VStack(alignment: .leading, spacing: 5) {
                        Text(detail)
                            .font(.system(size: 13, weight: .heavy, design: .rounded))
                            .foregroundColor(Color(hex: 0xFFD60A))
                        ZStack(alignment: .leading) {
                            Capsule().fill(style.trackFill).frame(height: 8)
                            Capsule()
                                .fill(LinearGradient(colors: [Color(hex: 0xFF9F0A), Color(hex: 0x30D158)], startPoint: .leading, endPoint: .trailing))
                                .scaleEffect(x: stage ? 1.0 : 0.35, y: 1, anchor: .leading)
                                .frame(height: 8)
                        }
                    }
                }
                Spacer(minLength: 0)
            }
            .onAppear {
                stage = false
                withAnimation(.spring(response: 0.75, dampingFraction: 0.78)) {
                    stage = true
                }
            }
            .id(triggerKey)

        case .scoreboard:
            VStack(spacing: 8) {
                HStack {
                    Text(title)
                        .font(.system(size: 10, weight: .bold, design: .rounded))
                        .tracking(0.8)
                        .foregroundColor(style.secondaryText)
                    Spacer()
                    Text(badge)
                        .font(.system(size: 9, weight: .bold))
                        .foregroundColor(.white)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 2)
                        .background(Capsule().fill(Color(hex: 0xFF453A)))
                }

                HStack {
                    VStack(spacing: 2) {
                        Text("US")
                            .font(.system(size: 11, weight: .bold))
                            .foregroundColor(Color(hex: 0x30D158))
                        Text(stage ? "100" : "98")
                            .font(.system(size: 32, weight: .heavy, design: .rounded))
                            .foregroundColor(style.primaryText)
                            .monospacedDigit()
                    }
                    .frame(maxWidth: .infinity)

                    Text("—")
                        .font(.system(size: 20, weight: .bold))
                        .foregroundColor(style.secondaryText)

                    VStack(spacing: 2) {
                        Text("THEM")
                            .font(.system(size: 11, weight: .bold))
                            .foregroundColor(style.secondaryText)
                        Text("0")
                            .font(.system(size: 32, weight: .heavy, design: .rounded))
                            .foregroundColor(style.secondaryText)
                            .monospacedDigit()
                    }
                    .frame(maxWidth: .infinity)
                }

                Text(detail)
                    .font(.system(size: 10, weight: .semibold, design: .monospaced))
                    .foregroundColor(style.secondaryText)
            }
            .onAppear {
                stage = false
                withAnimation(.spring(response: 0.5, dampingFraction: 0.7).delay(0.4)) {
                    stage = true
                }
            }
            .id(triggerKey)

        case .casino:
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text(title)
                        .font(.system(size: 10.5, weight: .bold, design: .rounded))
                        .tracking(0.8)
                        .foregroundColor(Color(hex: 0xFF453A))
                    Spacer()
                    Text(badge)
                        .font(.system(size: 9.5, weight: .bold))
                        .foregroundColor(Color(hex: 0xFFD60A))
                }

                HStack(spacing: 14) {
                    Text("🎲")
                        .font(.system(size: 40))
                        .rotationEffect(.degrees(stage ? 360 : 0))
                    VStack(alignment: .leading, spacing: 2) {
                        Text("JACKPOT · 777")
                            .font(.system(size: 16, weight: .heavy, design: .rounded))
                            .foregroundColor(style.primaryText)
                        Text(detail)
                            .font(.system(size: 10.5, weight: .medium))
                            .foregroundColor(style.secondaryText)
                            .lineLimit(2)
                    }
                    Spacer()
                }
                Spacer(minLength: 0)
            }
            .onAppear {
                stage = false
                withAnimation(.spring(response: 0.8, dampingFraction: 0.65)) {
                    stage = true
                }
            }
            .id(triggerKey)
        }
    }
}

// MARK: - 35. Originality Scanner Widget (Like Fair Trade!)

private struct OriginalityScannerWidget: View {
    let style: LiveOSStyle
    let title: String
    let count: Int
    let emoji: String
    let subtitle: String
    let triggerKey: Int

    @State private var shownCount = 0

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                HStack(spacing: 5) {
                    Image(systemName: "viewfinder")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundColor(Color(hex: 0xFF375F))
                    Text(title)
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundColor(style.primaryText)
                }
                Spacer()
                Text(shownCount >= count ? "done" : "scanning…")
                    .font(.system(size: 9.5, weight: .bold))
                    .foregroundColor(shownCount >= count ? Color(hex: 0x30D158) : style.secondaryText)
            }

            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text("\(count == 0 ? 1 : shownCount)")
                    .font(.system(size: 32, weight: .heavy, design: .rounded))
                    .foregroundColor(count == 0 ? Color(hex: 0x30D158) : Color(hex: 0xFF375F))
                    .monospacedDigit()
                Text(subtitle)
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundColor(style.secondaryText)
            }

            HStack(spacing: 5) {
                ForEach(0..<max(1, min(7, count == 0 ? 1 : shownCount)), id: \.self) { _ in
                    Text(emoji)
                        .font(.system(size: 17))
                        .transition(.scale.combined(with: .opacity))
                }
                Spacer()
            }
            Spacer(minLength: 0)
        }
        .onAppear {
            shownCount = 0
            let target = max(1, count)
            Task { @MainActor in
                for i in 1...target {
                    try? await Task.sleep(nanoseconds: 140_000_000)
                    withAnimation(.spring(response: 0.3, dampingFraction: 0.7)) {
                        shownCount = i
                    }
                }
            }
        }
        .id(triggerKey)
    }
}

// MARK: - 36. Voice Memo Widget

private struct VoiceMemoWidget: View {
    let style: LiveOSStyle
    let title: String
    let durationLabel: String
    let songTime: TimeInterval
    let isPlaying: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                HStack(spacing: 5) {
                    Circle()
                        .fill(Color(hex: 0xFF453A))
                        .frame(width: 7, height: 7)
                        .opacity(Int(songTime * 2) % 2 == 0 ? 1.0 : 0.35)
                    Text(title)
                        .font(.system(size: 12, weight: .bold))
                        .foregroundColor(style.primaryText)
                }
                Spacer()
                Text(durationLabel)
                    .font(.system(size: 10.5, weight: .semibold, design: .monospaced))
                    .foregroundColor(Color(hex: 0xFF453A))
            }

            Spacer(minLength: 0)

            HStack(alignment: .center, spacing: 3) {
                ForEach(0..<26, id: \.self) { i in
                    let amp = isPlaying ? abs(sin(songTime * 6.4 + Double(i) * 0.45) * cos(Double(i) * 0.3)) : 0.25
                    Capsule()
                        .fill(Color(hex: 0xFF453A))
                        .frame(maxWidth: .infinity)
                        .frame(height: max(6, CGFloat(amp * 46)))
                }
            }
            .frame(height: 50)

            HStack {
                Text("Voice Memos · Recording")
                    .font(.system(size: 10, weight: .medium))
                    .foregroundColor(style.secondaryText)
                Spacer()
            }
        }
    }
}

// MARK: - 37. Translate Widget

private struct TranslateWidget: View {
    let style: LiveOSStyle
    let sourceLang: String
    let sourceText: String
    let targetLang: String
    let targetText: String
    let triggerKey: Int

    @State private var revealed = false

    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            HStack {
                HStack(spacing: 5) {
                    Image(systemName: "globe")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundColor(Color(hex: 0x0A84FF))
                    Text("Translate")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundColor(style.primaryText)
                }
                Spacer()
                Text("\(sourceLang) → \(targetLang)")
                    .font(.system(size: 9.5, weight: .bold))
                    .foregroundColor(Color(hex: 0x0A84FF))
            }

            Text(sourceText)
                .font(.system(size: 13.5, weight: .bold))
                .foregroundColor(style.primaryText)
                .lineLimit(1)

            Divider().opacity(0.3)

            Text(targetText)
                .font(.system(size: 13.5, weight: .bold))
                .foregroundColor(Color(hex: 0x5AC8FA))
                .opacity(revealed ? 1.0 : 0.0)
                .offset(y: revealed ? 0 : 6)
                .lineLimit(1)

            Spacer(minLength: 0)
        }
        .onAppear {
            revealed = false
            withAnimation(.spring(response: 0.48, dampingFraction: 0.8).delay(0.22)) {
                revealed = true
            }
        }
        .id(triggerKey)
    }
}

// MARK: - 38. Compass Widget

private struct CompassWidget: View {
    let style: LiveOSStyle
    let heading: Int
    let direction: String
    let detail: String
    let triggerKey: Int

    @State private var angle: Double = -45

    var body: some View {
        HStack(spacing: 16) {
            ZStack {
                Circle()
                    .stroke(style.trackFill, lineWidth: 3)
                    .frame(width: 76, height: 76)
                Text("N")
                    .font(.system(size: 9, weight: .bold))
                    .foregroundColor(Color(hex: 0xFF453A))
                    .offset(y: -26)
                Image(systemName: "location.north.fill")
                    .font(.system(size: 24, weight: .bold))
                    .foregroundColor(Color(hex: 0xFF453A))
                    .rotationEffect(.degrees(angle))
            }
            .frame(width: 80, height: 80)

            VStack(alignment: .leading, spacing: 3) {
                Text("COMPASS")
                    .font(.system(size: 9.5, weight: .bold, design: .rounded))
                    .foregroundColor(style.secondaryText)
                Text("\(heading)° \(direction)")
                    .font(.system(size: 28, weight: .heavy, design: .rounded))
                    .foregroundColor(style.primaryText)
                Text(detail)
                    .font(.system(size: 10.5, weight: .medium))
                    .foregroundColor(style.secondaryText)
                    .lineLimit(1)
            }
            Spacer()
        }
        .onAppear {
            angle = Double(heading) - 90
            withAnimation(.spring(response: 0.9, dampingFraction: 0.72)) {
                angle = Double(heading)
            }
        }
        .id(triggerKey)
    }
}

// MARK: - 39. Calculator Widget

private struct CalculatorWidget: View {
    let style: LiveOSStyle
    let expression: String
    let result: String
    let triggerKey: Int

    @State private var showResult = false

    var body: some View {
        VStack(alignment: .trailing, spacing: 6) {
            HStack {
                HStack(spacing: 5) {
                    Image(systemName: "plus.forwardslash.minus")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundColor(Color(hex: 0xFF9F0A))
                    Text("Calculator")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundColor(style.primaryText)
                }
                Spacer()
                Text(expression)
                    .font(.system(size: 11, weight: .medium, design: .monospaced))
                    .foregroundColor(style.secondaryText)
            }

            Spacer(minLength: 0)

            Text(showResult ? result : expression)
                .font(.system(size: 32, weight: .bold, design: .rounded))
                .foregroundColor(style.primaryText)
                .monospacedDigit()
                .lineLimit(1)

            HStack(spacing: 6) {
                ForEach(["÷", "×", "−", "+", "="], id: \.self) { op in
                    Circle()
                        .fill(op == "=" ? Color(hex: 0xFF9F0A) : style.trackFill)
                        .frame(width: 24, height: 24)
                        .overlay(Text(op).font(.system(size: 12, weight: .bold)).foregroundColor(op == "=" ? .white : style.primaryText))
                }
            }
        }
        .onAppear {
            showResult = false
            withAnimation(.spring(response: 0.4, dampingFraction: 0.78).delay(0.35)) {
                showResult = true
            }
        }
        .id(triggerKey)
    }
}

// MARK: - 40. FM Radio Tuner Widget

private struct RadioTunerWidget: View {
    let style: LiveOSStyle
    let frequency: String
    let station: String
    let songTime: TimeInterval
    let isPlaying: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                HStack(spacing: 5) {
                    Image(systemName: "radio.fill")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundColor(Color(hex: 0xFF375F))
                    Text(station)
                        .font(.system(size: 10.5, weight: .bold))
                        .foregroundColor(style.primaryText)
                        .lineLimit(1)
                }
                Spacer()
                Text("ON AIR")
                    .font(.system(size: 8.5, weight: .bold))
                    .foregroundColor(.white)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(Capsule().fill(Color(hex: 0xFF375F)))
            }

            Text(frequency)
                .font(.system(size: 30, weight: .heavy, design: .rounded))
                .foregroundColor(style.primaryText)

            ZStack {
                HStack(spacing: 7) {
                    ForEach(0..<22, id: \.self) { i in
                        Rectangle()
                            .fill(i % 5 == 0 ? style.primaryText.opacity(0.7) : style.secondaryText.opacity(0.35))
                            .frame(width: 1.5, height: i % 5 == 0 ? 18 : 10)
                    }
                }
                Rectangle()
                    .fill(Color(hex: 0xFF375F))
                    .frame(width: 2.5, height: 26)
                    .offset(x: isPlaying ? CGFloat(sin(songTime * 1.6) * 28) : 0)
            }
            .frame(maxWidth: .infinity)
        }
    }
}

// MARK: - 41. Screen Time Widget

private struct ScreenTimeWidget: View {
    let style: LiveOSStyle
    let title: String
    let hours: String
    let subtitle: String
    let triggerKey: Int

    @State private var barScale: CGFloat = 0.1

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(title)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundColor(style.primaryText)
                Spacer()
                Text(hours)
                    .font(.system(size: 13, weight: .heavy, design: .rounded))
                    .foregroundColor(Color(hex: 0x5AC8FA))
            }

            HStack(alignment: .bottom, spacing: 6) {
                ForEach([0.45, 0.72, 0.58, 0.90, 0.82, 0.96, 1.0], id: \.self) { h in
                    RoundedRectangle(cornerRadius: 4, style: .continuous)
                        .fill(LinearGradient(colors: [Color(hex: 0x5AC8FA), Color(hex: 0x0A84FF)], startPoint: .top, endPoint: .bottom))
                        .frame(maxWidth: .infinity)
                        .frame(height: max(8, CGFloat(h * 52) * barScale))
                }
            }
            .frame(height: 54, alignment: .bottom)

            Text(subtitle)
                .font(.system(size: 10, weight: .medium))
                .foregroundColor(style.secondaryText)
                .lineLimit(1)
        }
        .onAppear {
            barScale = 0.15
            withAnimation(.spring(response: 0.75, dampingFraction: 0.76)) {
                barScale = 1.0
            }
        }
        .id(triggerKey)
    }
}

// MARK: - 42. Face ID / Vault Lock Widget

private struct FaceIDWidget: View {
    let style: LiveOSStyle
    let isUnlocked: Bool
    let title: String
    let detail: String
    let triggerKey: Int

    @State private var verified = false

    var body: some View {
        let tint = isUnlocked ? Color(hex: 0x30D158) : Color(hex: 0xFF9F0A)
        HStack(spacing: 14) {
            ZStack {
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .fill(tint.opacity(0.18))
                    .frame(width: 66, height: 66)
                Image(systemName: verified ? (isUnlocked ? "checkmark.circle.fill" : "lock.fill") : "faceid")
                    .font(.system(size: 32, weight: .semibold))
                    .foregroundColor(tint)
                    .scaleEffect(verified ? 1.06 : 0.96)
            }

            VStack(alignment: .leading, spacing: 3) {
                Text("SECURITY")
                    .font(.system(size: 9.5, weight: .bold, design: .rounded))
                    .tracking(0.6)
                    .foregroundColor(tint)
                Text(title)
                    .font(.system(size: 16, weight: .bold))
                    .foregroundColor(style.primaryText)
                    .lineLimit(1)
                Text(detail)
                    .font(.system(size: 10.5, weight: .medium))
                    .foregroundColor(style.secondaryText)
                    .lineLimit(2)
            }
            Spacer()
        }
        .onAppear {
            verified = false
            withAnimation(.spring(response: 0.45, dampingFraction: 0.72).delay(0.45)) {
                verified = true
            }
        }
        .id(triggerKey)
    }
}
