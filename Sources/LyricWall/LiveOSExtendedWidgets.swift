import SwiftUI

// MARK: - Extended Widget Renderer (12 Apple-OS Animated Templates for 72+ Categories)

struct ExtendedLiveWidgetView: View {
    let data: ExtendedWidgetData
    let style: LiveOSStyle
    let triggerKey: Int
    let isPlaying: Bool
    let songTime: TimeInterval

    var body: some View {
        let accent = Color(hex: data.accentHex)
        let accent2 = Color(hex: data.secondaryAccentHex ?? data.accentHex)

        switch data.template {
        case .liveActivityBar:
            LiveActivityBarTemplate(data: data, style: style, accent: accent, accent2: accent2, triggerKey: triggerKey)
        case .paymentReceipt:
            PaymentReceiptTemplate(data: data, style: style, accent: accent, triggerKey: triggerKey)
        case .mediaPlayerCard:
            MediaPlayerTemplate(data: data, style: style, accent: accent, accent2: accent2, isPlaying: isPlaying, songTime: songTime)
        case .socialPostCard:
            SocialPostTemplate(data: data, style: style, accent: accent, triggerKey: triggerKey)
        case .passTicketCard:
            PassTicketTemplate(data: data, style: style, accent: accent, accent2: accent2, triggerKey: triggerKey)
        case .meterGaugeCard:
            MeterGaugeTemplate(data: data, style: style, accent: accent, accent2: accent2, triggerKey: triggerKey)
        case .liveScoreCard:
            LiveScoreTemplate(data: data, style: style, accent: accent, accent2: accent2, songTime: songTime)
        case .systemBannerCard:
            SystemBannerTemplate(data: data, style: style, accent: accent, triggerKey: triggerKey, songTime: songTime)
        case .documentPreviewCard:
            DocumentPreviewTemplate(data: data, style: style, accent: accent, triggerKey: triggerKey)
        case .gridStatusCard:
            GridStatusTemplate(data: data, style: style, accent: accent, accent2: accent2, triggerKey: triggerKey)
        case .fortuneOrbCard:
            FortuneOrbTemplate(data: data, style: style, accent: accent, accent2: accent2, songTime: songTime)
        case .commerceOrderCard:
            CommerceOrderTemplate(data: data, style: style, accent: accent, triggerKey: triggerKey)
        }
    }
}

// MARK: - Shared Header Helper

private struct ExtendedWidgetHeader: View {
    let appName: String
    let symbolName: String
    let badge: String
    let accent: Color
    let style: LiveOSStyle

    var body: some View {
        HStack {
            HStack(spacing: 5) {
                Image(systemName: symbolName)
                    .font(.system(size: 10.5, weight: .bold))
                    .foregroundColor(accent)
                Text(appName)
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundColor(style.primaryText)
                    .lineLimit(1)
            }
            Spacer(minLength: 6)
            Text(badge)
                .font(.system(size: 9, weight: .bold, design: .rounded))
                .foregroundColor(accent)
                .padding(.horizontal, 7)
                .padding(.vertical, 2.5)
                .background(Capsule().fill(accent.opacity(0.16)))
                .lineLimit(1)
        }
    }
}

// MARK: - Template 1: Live Activity Tracker Bar (Uber, DoorDash, Shipping, Transit)

private struct LiveActivityBarTemplate: View {
    let data: ExtendedWidgetData
    let style: LiveOSStyle
    let accent: Color
    let accent2: Color
    let triggerKey: Int

    @State private var animProgress: CGFloat = 0.08

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            ExtendedWidgetHeader(appName: data.appName, symbolName: data.symbolName, badge: data.badge, accent: accent, style: style)

            HStack(alignment: .center, spacing: 10) {
                ZStack {
                    RoundedRectangle(cornerRadius: 11, style: .continuous)
                        .fill(accent.opacity(0.18))
                        .frame(width: 40, height: 40)
                    Text(data.emoji)
                        .font(.system(size: 20))
                }

                VStack(alignment: .leading, spacing: 2) {
                    Text(data.headline)
                        .font(.system(size: 14.5, weight: .bold))
                        .foregroundColor(style.primaryText)
                        .lineLimit(1)
                    Text(data.subheadline)
                        .font(.system(size: 10.5, weight: .medium))
                        .foregroundColor(style.secondaryText)
                        .lineLimit(1)
                }

                Spacer(minLength: 4)

                VStack(alignment: .trailing, spacing: 1) {
                    Text(data.metricValue)
                        .font(.system(size: 14, weight: .heavy, design: .rounded))
                        .foregroundColor(accent)
                    Text(data.metricLabel)
                        .font(.system(size: 8.5, weight: .bold))
                        .foregroundColor(style.secondaryText)
                }
            }

            Spacer(minLength: 0)

            // Live Activity traveling dot + milestone route track
            GeometryReader { geo in
                let w = max(20, geo.size.width)
                let fillW = max(14, w * animProgress)
                ZStack(alignment: .leading) {
                    Capsule()
                        .fill(style.trackFill)
                        .frame(height: 6)
                    Capsule()
                        .fill(LinearGradient(colors: [accent, accent2], startPoint: .leading, endPoint: .trailing))
                        .frame(width: fillW, height: 6)
                    Circle()
                        .fill(Color.white)
                        .frame(width: 14, height: 14)
                        .overlay(
                            Image(systemName: data.symbolName)
                                .font(.system(size: 7.5, weight: .bold))
                                .foregroundColor(accent)
                        )
                        .shadow(color: accent.opacity(0.6), radius: 5)
                        .offset(x: min(w - 14, max(0, fillW - 7)))
                }
                .frame(maxHeight: .infinity)
            }
            .frame(height: 16)

            if !data.pills.isEmpty {
                HStack(spacing: 6) {
                    ForEach(Array(data.pills.prefix(3).enumerated()), id: \.offset) { idx, pill in
                        Text(pill)
                            .font(.system(size: 8.5, weight: .semibold))
                            .foregroundColor(idx == 0 ? accent : style.secondaryText)
                            .lineLimit(1)
                        if idx < min(2, data.pills.count - 1) {
                            Spacer()
                        }
                    }
                }
            }
        }
        .onAppear {
            animProgress = 0.12
            withAnimation(.spring(response: 0.95, dampingFraction: 0.80)) {
                animProgress = CGFloat(max(0.22, min(0.96, data.progress)))
            }
        }
        .id(triggerKey)
    }
}

// MARK: - Template 2: Payment & Transfer Receipt (CashApp, Bank, Crypto, Rent)

private struct PaymentReceiptTemplate: View {
    let data: ExtendedWidgetData
    let style: LiveOSStyle
    let accent: Color
    let triggerKey: Int

    @State private var popScale: CGFloat = 0.72

    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            ExtendedWidgetHeader(appName: data.appName, symbolName: data.symbolName, badge: data.badge, accent: accent, style: style)

            HStack(alignment: .center, spacing: 10) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(data.metricValue)
                        .font(.system(size: 25, weight: .heavy, design: .rounded))
                        .foregroundColor(style.primaryText)
                        .lineLimit(1)
                        .minimumScaleFactor(0.75)
                    Text(data.headline)
                        .font(.system(size: 11.5, weight: .semibold))
                        .foregroundColor(accent)
                        .lineLimit(1)
                }

                Spacer(minLength: 4)

                ZStack {
                    Circle()
                        .fill(accent.opacity(0.18))
                        .frame(width: 42, height: 42)
                    Image(systemName: "checkmark.circle.fill")
                        .font(.system(size: 22, weight: .bold))
                        .foregroundColor(accent)
                        .scaleEffect(popScale)
                }
            }

            Spacer(minLength: 0)

            HStack {
                Text(data.subheadline)
                    .font(.system(size: 10, weight: .medium))
                    .foregroundColor(style.secondaryText)
                    .lineLimit(1)
                Spacer()
                if let firstPill = data.pills.first {
                    Text(firstPill)
                        .font(.system(size: 9, weight: .bold, design: .monospaced))
                        .foregroundColor(style.primaryText.opacity(0.85))
                        .padding(.horizontal, 7)
                        .padding(.vertical, 3)
                        .background(Capsule().fill(style.trackFill))
                }
            }
        }
        .onAppear {
            popScale = 0.65
            withAnimation(.spring(response: 0.50, dampingFraction: 0.62)) {
                popScale = 1.0
            }
        }
        .id(triggerKey)
    }
}

// MARK: - Template 3: Media & Stream Player (Shazam, Cinema, YouTube, Twitch, Podcast, Karaoke, BPM)

private struct MediaPlayerTemplate: View {
    let data: ExtendedWidgetData
    let style: LiveOSStyle
    let accent: Color
    let accent2: Color
    let isPlaying: Bool
    let songTime: TimeInterval

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            ExtendedWidgetHeader(appName: data.appName, symbolName: data.symbolName, badge: data.badge, accent: accent, style: style)

            HStack(spacing: 11) {
                ZStack {
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .fill(LinearGradient(colors: [accent.opacity(0.32), accent2.opacity(0.15)], startPoint: .topLeading, endPoint: .bottomTrailing))
                        .frame(width: 46, height: 46)
                    let pulse = isPlaying ? (1.0 + 0.08 * sin(songTime * 5.0)) : 1.0
                    Text(data.emoji)
                        .font(.system(size: 22))
                        .scaleEffect(pulse)
                }

                VStack(alignment: .leading, spacing: 2) {
                    Text(data.headline)
                        .font(.system(size: 14, weight: .bold))
                        .foregroundColor(style.primaryText)
                        .lineLimit(1)
                    Text(data.subheadline)
                        .font(.system(size: 10.5, weight: .medium))
                        .foregroundColor(style.secondaryText)
                        .lineLimit(1)
                }
                Spacer(minLength: 0)
            }

            Spacer(minLength: 0)

            HStack(alignment: .center, spacing: 8) {
                // Live reactive mini waveform bars
                HStack(alignment: .bottom, spacing: 3) {
                    ForEach(0..<10, id: \.self) { i in
                        let wave = isPlaying ? (0.3 + 0.7 * abs(sin(songTime * 6.0 + Double(i) * 0.65))) : 0.35
                        Capsule()
                            .fill(accent)
                            .frame(width: 3.5, height: max(5, CGFloat(wave * 20)))
                    }
                }
                .frame(height: 20, alignment: .bottom)

                Spacer()

                Text(data.metricValue)
                    .font(.system(size: 11, weight: .bold, design: .rounded))
                    .foregroundColor(style.primaryText)
                Text(data.metricLabel)
                    .font(.system(size: 9.5, weight: .semibold))
                    .foregroundColor(accent)
            }
        }
    }
}

// MARK: - Template 4: Social / Comms Card (Mail, FaceTime, Snap, IG, TikTok, X, Discord, Match, Poll, BeReal)

private struct SocialPostTemplate: View {
    let data: ExtendedWidgetData
    let style: LiveOSStyle
    let accent: Color
    let triggerKey: Int

    @State private var appeared = false

    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            ExtendedWidgetHeader(appName: data.appName, symbolName: data.symbolName, badge: data.badge, accent: accent, style: style)

            HStack(spacing: 9) {
                ZStack {
                    Circle()
                        .fill(accent.opacity(0.22))
                        .frame(width: 34, height: 34)
                    Text(data.emoji)
                        .font(.system(size: 17))
                }
                VStack(alignment: .leading, spacing: 1.5) {
                    Text(data.headline)
                        .font(.system(size: 13.5, weight: .bold))
                        .foregroundColor(style.primaryText)
                        .lineLimit(1)
                    Text(data.subheadline)
                        .font(.system(size: 10.5, weight: .medium))
                        .foregroundColor(style.secondaryText)
                        .lineLimit(1)
                }
                Spacer(minLength: 0)
            }

            Spacer(minLength: 0)

            HStack(spacing: 6) {
                ForEach(Array(data.pills.prefix(2).enumerated()), id: \.offset) { idx, pill in
                    Text(pill)
                        .font(.system(size: 9.5, weight: .bold))
                        .foregroundColor(idx == 0 ? .white : style.primaryText)
                        .padding(.horizontal, 9)
                        .padding(.vertical, 4)
                        .background(
                            Capsule().fill(idx == 0 ? accent : style.trackFill)
                        )
                        .scaleEffect(appeared ? 1.0 : 0.85)
                }
                Spacer()
                Text(data.metricValue)
                    .font(.system(size: 11, weight: .heavy, design: .rounded))
                    .foregroundColor(accent)
            }
        }
        .onAppear {
            appeared = false
            withAnimation(.spring(response: 0.45, dampingFraction: 0.70)) {
                appeared = true
            }
        }
        .id(triggerKey)
    }
}

// MARK: - Template 5: Perforated Wallet Pass / Digital Key (Concert Ticket, Hotel Key, Car Key, Passport)

private struct PassTicketTemplate: View {
    let data: ExtendedWidgetData
    let style: LiveOSStyle
    let accent: Color
    let accent2: Color
    let triggerKey: Int

    @State private var shimmer = false

    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            ExtendedWidgetHeader(appName: data.appName, symbolName: data.symbolName, badge: data.badge, accent: accent, style: style)

            HStack(spacing: 10) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(data.headline)
                        .font(.system(size: 15, weight: .heavy))
                        .foregroundColor(style.primaryText)
                        .lineLimit(1)
                    Text(data.subheadline)
                        .font(.system(size: 10.5, weight: .medium))
                        .foregroundColor(style.secondaryText)
                        .lineLimit(1)
                }
                Spacer()
                Text(data.emoji)
                    .font(.system(size: 24))
                    .scaleEffect(shimmer ? 1.08 : 0.96)
            }

            // Perforated dashed ticket tear line
            Rectangle()
                .fill(Color.clear)
                .frame(height: 1)
                .overlay(
                    GeometryReader { g in
                        Path { p in
                            p.move(to: CGPoint(x: 0, y: 0.5))
                            p.addLine(to: CGPoint(x: g.size.width, y: 0.5))
                        }
                        .stroke(style.secondaryText.opacity(0.35), style: StrokeStyle(lineWidth: 1, dash: [4, 3]))
                    }
                )

            Spacer(minLength: 0)

            HStack(spacing: 12) {
                ForEach(Array(data.pills.prefix(3).enumerated()), id: \.offset) { idx, pill in
                    let parts = pill.components(separatedBy: ":")
                    VStack(alignment: .leading, spacing: 1) {
                        Text(parts.first?.uppercased() ?? "PASS")
                            .font(.system(size: 7.5, weight: .bold))
                            .tracking(0.5)
                            .foregroundColor(style.secondaryText)
                        Text(parts.count > 1 ? parts[1].trimmingCharacters(in: .whitespaces) : pill)
                            .font(.system(size: 11.5, weight: .heavy, design: .rounded))
                            .foregroundColor(idx == 0 ? accent : style.primaryText)
                    }
                    if idx < min(2, data.pills.count - 1) { Spacer() }
                }
            }
        }
        .onAppear {
            shimmer = false
            withAnimation(.easeInOut(duration: 0.85).repeatForever(autoreverses: true)) {
                shimmer = true
            }
        }
        .id(triggerKey)
    }
}

// MARK: - Template 6: Animated Meter & Arc Gauge (Speedometer, Fuel, Sleep, Water, Steps, Caffeine, Signal, AQI, UV)

private struct MeterGaugeTemplate: View {
    let data: ExtendedWidgetData
    let style: LiveOSStyle
    let accent: Color
    let accent2: Color
    let triggerKey: Int

    @State private var level: CGFloat = 0.05

    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            ExtendedWidgetHeader(appName: data.appName, symbolName: data.symbolName, badge: data.badge, accent: accent, style: style)

            HStack(alignment: .center, spacing: 12) {
                // Circular Apple Watch-style animated gauge ring
                ZStack {
                    Circle()
                        .stroke(style.trackFill, lineWidth: 7)
                        .frame(width: 58, height: 58)
                    Circle()
                        .trim(from: 0, to: level)
                        .stroke(
                            AngularGradient(colors: [accent, accent2, accent], center: .center),
                            style: StrokeStyle(lineWidth: 7, lineCap: .round)
                        )
                        .rotationEffect(.degrees(-90))
                        .frame(width: 58, height: 58)
                        .shadow(color: accent.opacity(0.45), radius: 5)
                    Text(data.emoji)
                        .font(.system(size: 20))
                }

                VStack(alignment: .leading, spacing: 2) {
                    Text(data.metricValue)
                        .font(.system(size: 22, weight: .heavy, design: .rounded))
                        .foregroundColor(style.primaryText)
                        .lineLimit(1)
                        .minimumScaleFactor(0.75)
                    Text(data.headline)
                        .font(.system(size: 11.5, weight: .semibold))
                        .foregroundColor(accent)
                        .lineLimit(1)
                    Text(data.subheadline)
                        .font(.system(size: 10, weight: .medium))
                        .foregroundColor(style.secondaryText)
                        .lineLimit(1)
                }
                Spacer(minLength: 0)
            }

            Spacer(minLength: 0)
        }
        .onAppear {
            level = 0.08
            withAnimation(.spring(response: 0.9, dampingFraction: 0.78)) {
                level = CGFloat(max(0.12, min(1.0, data.progress)))
            }
        }
        .id(triggerKey)
    }
}

// MARK: - Template 7: Sports & Competition Live Scoreboard (NBA, NFL, Soccer, Boxing, F1, Chess, Esports)

private struct LiveScoreTemplate: View {
    let data: ExtendedWidgetData
    let style: LiveOSStyle
    let accent: Color
    let accent2: Color
    let songTime: TimeInterval

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                HStack(spacing: 5) {
                    Circle()
                        .fill(Color(hex: 0xFF453A))
                        .frame(width: 6, height: 6)
                        .opacity(0.5 + 0.5 * abs(sin(songTime * 4.0)))
                    Text(data.appName.uppercased())
                        .font(.system(size: 10, weight: .heavy, design: .rounded))
                        .tracking(0.6)
                        .foregroundColor(accent)
                }
                Spacer()
                Text(data.badge)
                    .font(.system(size: 9.5, weight: .bold, design: .monospaced))
                    .foregroundColor(style.secondaryText)
            }

            HStack(alignment: .center) {
                VStack(spacing: 2) {
                    Text(data.pills.first ?? "HOME")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundColor(style.secondaryText)
                    Text(data.metricValue)
                        .font(.system(size: 24, weight: .heavy, design: .rounded))
                        .foregroundColor(style.primaryText)
                        .lineLimit(1)
                        .minimumScaleFactor(0.75)
                }
                .frame(maxWidth: .infinity)

                ZStack {
                    Circle()
                        .fill(accent.opacity(0.18))
                        .frame(width: 36, height: 36)
                    Text(data.emoji)
                        .font(.system(size: 18))
                }

                VStack(spacing: 2) {
                    Text(data.pills.count > 1 ? data.pills[1] : "STATUS")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundColor(style.secondaryText)
                    Text(data.metricLabel)
                        .font(.system(size: 15, weight: .heavy, design: .rounded))
                        .foregroundColor(accent)
                        .lineLimit(1)
                }
                .frame(maxWidth: .infinity)
            }
            .padding(.vertical, 6)
            .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(style.trackFill.opacity(0.55)))

            Spacer(minLength: 0)

            HStack {
                Text(data.headline)
                    .font(.system(size: 11, weight: .bold))
                    .foregroundColor(style.primaryText)
                    .lineLimit(1)
                Spacer()
                Text(data.subheadline)
                    .font(.system(size: 10, weight: .medium))
                    .foregroundColor(style.secondaryText)
                    .lineLimit(1)
            }
        }
    }
}

// MARK: - Template 8: macOS / iOS Hardware & System HUD (AirPods, Find My, SOS, VPN, Rec, OS Update, iCloud)

private struct SystemBannerTemplate: View {
    let data: ExtendedWidgetData
    let style: LiveOSStyle
    let accent: Color
    let triggerKey: Int
    let songTime: TimeInterval

    @State private var ringScale: CGFloat = 0.82

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            ExtendedWidgetHeader(appName: data.appName, symbolName: data.symbolName, badge: data.badge, accent: accent, style: style)

            HStack(spacing: 12) {
                ZStack {
                    Circle()
                        .stroke(accent.opacity(0.28), lineWidth: 2)
                        .frame(width: 52, height: 52)
                        .scaleEffect(0.94 + 0.10 * sin(songTime * 3.8))
                    Circle()
                        .fill(accent.opacity(0.20))
                        .frame(width: 42, height: 42)
                    Image(systemName: data.symbolName)
                        .font(.system(size: 18, weight: .bold))
                        .foregroundColor(accent)
                        .scaleEffect(ringScale)
                }

                VStack(alignment: .leading, spacing: 2.5) {
                    Text(data.headline)
                        .font(.system(size: 14, weight: .bold))
                        .foregroundColor(style.primaryText)
                        .lineLimit(1)
                    Text(data.subheadline)
                        .font(.system(size: 10.5, weight: .medium))
                        .foregroundColor(style.secondaryText)
                        .lineLimit(1)
                    HStack(spacing: 6) {
                        Text(data.metricValue)
                            .font(.system(size: 10, weight: .heavy, design: .rounded))
                            .foregroundColor(accent)
                        Text("· \(data.metricLabel)")
                            .font(.system(size: 10, weight: .medium))
                            .foregroundColor(style.secondaryText)
                    }
                }
                Spacer(minLength: 0)
            }

            Spacer(minLength: 0)

            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(style.trackFill).frame(height: 5)
                    Capsule()
                        .fill(accent)
                        .frame(width: max(12, geo.size.width * CGFloat(max(0.1, min(1.0, data.progress)))), height: 5)
                }
            }
            .frame(height: 5)
        }
        .onAppear {
            ringScale = 0.74
            withAnimation(.spring(response: 0.55, dampingFraction: 0.66)) {
                ringScale = 1.0
            }
        }
        .id(triggerKey)
    }
}

// MARK: - Template 9: Document / Reader / Browser Preview (Books, News, Journal, Dictionary, Safari, Rx)

private struct DocumentPreviewTemplate: View {
    let data: ExtendedWidgetData
    let style: LiveOSStyle
    let accent: Color
    let triggerKey: Int

    @State private var reveal = false

    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            ExtendedWidgetHeader(appName: data.appName, symbolName: data.symbolName, badge: data.badge, accent: accent, style: style)

            HStack(alignment: .top, spacing: 9) {
                RoundedRectangle(cornerRadius: 2.5, style: .continuous)
                    .fill(accent)
                    .frame(width: 3.5, height: 48)

                VStack(alignment: .leading, spacing: 3) {
                    Text(data.headline)
                        .font(.system(size: 14, weight: .bold))
                        .foregroundColor(style.primaryText)
                        .lineLimit(2)
                    Text(data.subheadline)
                        .font(.system(size: 10.5, weight: .medium))
                        .foregroundColor(style.secondaryText)
                        .lineLimit(2)
                }
                Spacer(minLength: 0)
            }
            .opacity(reveal ? 1 : 0.35)
            .offset(y: reveal ? 0 : 4)

            Spacer(minLength: 0)

            HStack(spacing: 6) {
                Text(data.emoji)
                    .font(.system(size: 12))
                Text(data.metricValue)
                    .font(.system(size: 10, weight: .bold))
                    .foregroundColor(accent)
                Spacer()
                Text(data.metricLabel)
                    .font(.system(size: 9.5, weight: .medium))
                    .foregroundColor(style.secondaryText)
            }
        }
        .onAppear {
            reveal = false
            withAnimation(.easeOut(duration: 0.35)) {
                reveal = true
            }
        }
        .id(triggerKey)
    }
}

// MARK: - Template 10: Status Tiles Grid (Parking, Jewelry Vault, Trophy Case, Mood Check, Mindfulness)

private struct GridStatusTemplate: View {
    let data: ExtendedWidgetData
    let style: LiveOSStyle
    let accent: Color
    let accent2: Color
    let triggerKey: Int

    @State private var lit = false

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            ExtendedWidgetHeader(appName: data.appName, symbolName: data.symbolName, badge: data.badge, accent: accent, style: style)

            HStack(spacing: 8) {
                Text(data.emoji)
                    .font(.system(size: 22))
                VStack(alignment: .leading, spacing: 1) {
                    Text(data.headline)
                        .font(.system(size: 14, weight: .bold))
                        .foregroundColor(style.primaryText)
                        .lineLimit(1)
                    Text(data.subheadline)
                        .font(.system(size: 10, weight: .medium))
                        .foregroundColor(style.secondaryText)
                        .lineLimit(1)
                }
                Spacer()
            }

            Spacer(minLength: 0)

            HStack(spacing: 6) {
                let items = data.pills.isEmpty ? [data.metricValue, data.metricLabel] : Array(data.pills.prefix(3))
                ForEach(Array(items.enumerated()), id: \.offset) { idx, pill in
                    VStack(spacing: 2) {
                        Text(pill)
                            .font(.system(size: 10, weight: .bold, design: .rounded))
                            .foregroundColor(idx == 0 ? accent : style.primaryText)
                            .lineLimit(1)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 8)
                    .background(
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .fill(idx == 0 ? accent.opacity(lit ? 0.22 : 0.10) : style.trackFill.opacity(0.65))
                    )
                }
            }
        }
        .onAppear {
            lit = false
            withAnimation(.spring(response: 0.55, dampingFraction: 0.72)) {
                lit = true
            }
        }
        .id(triggerKey)
    }
}

// MARK: - Template 11: Mystical / Atmospheric Orb (Moon Phase, Magic 8-Ball, Astrology, Flashlight)

private struct FortuneOrbTemplate: View {
    let data: ExtendedWidgetData
    let style: LiveOSStyle
    let accent: Color
    let accent2: Color
    let songTime: TimeInterval

    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            ExtendedWidgetHeader(appName: data.appName, symbolName: data.symbolName, badge: data.badge, accent: accent, style: style)

            HStack(spacing: 12) {
                ZStack {
                    Circle()
                        .fill(
                            RadialGradient(
                                colors: [accent.opacity(0.65), accent2.opacity(0.18), Color.clear],
                                center: .center,
                                startRadius: 4,
                                endRadius: 30
                            )
                        )
                        .frame(width: 58, height: 58)
                        .scaleEffect(0.92 + 0.10 * sin(songTime * 2.8))

                    Circle()
                        .fill(accent.opacity(0.24))
                        .frame(width: 40, height: 40)
                        .overlay(Circle().strokeBorder(accent.opacity(0.55), lineWidth: 1))

                    Text(data.emoji)
                        .font(.system(size: 20))
                }

                VStack(alignment: .leading, spacing: 2.5) {
                    Text(data.headline)
                        .font(.system(size: 14.5, weight: .heavy))
                        .foregroundColor(style.primaryText)
                        .lineLimit(1)
                    Text(data.subheadline)
                        .font(.system(size: 10.5, weight: .medium))
                        .foregroundColor(style.secondaryText)
                        .lineLimit(2)
                    Text("\(data.metricValue) · \(data.metricLabel)")
                        .font(.system(size: 9.5, weight: .bold))
                        .foregroundColor(accent)
                        .lineLimit(1)
                }
                Spacer(minLength: 0)
            }

            Spacer(minLength: 0)
        }
    }
}

// MARK: - Template 12: Commerce / Drop / Checkout Card (Sneaker Drop, Shopping Cart, Auction Bid)

private struct CommerceOrderTemplate: View {
    let data: ExtendedWidgetData
    let style: LiveOSStyle
    let accent: Color
    let triggerKey: Int

    @State private var stamped = false

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            ExtendedWidgetHeader(appName: data.appName, symbolName: data.symbolName, badge: data.badge, accent: accent, style: style)

            HStack(spacing: 11) {
                ZStack {
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .fill(accent.opacity(0.18))
                        .frame(width: 46, height: 46)
                    Text(data.emoji)
                        .font(.system(size: 24))
                        .scaleEffect(stamped ? 1.0 : 0.72)
                }

                VStack(alignment: .leading, spacing: 2) {
                    Text(data.headline)
                        .font(.system(size: 14.5, weight: .heavy))
                        .foregroundColor(style.primaryText)
                        .lineLimit(1)
                    Text(data.subheadline)
                        .font(.system(size: 10.5, weight: .medium))
                        .foregroundColor(style.secondaryText)
                        .lineLimit(1)
                }

                Spacer(minLength: 4)

                Text(data.metricValue)
                    .font(.system(size: 15, weight: .heavy, design: .rounded))
                    .foregroundColor(accent)
            }

            Spacer(minLength: 0)

            HStack {
                Text(data.metricLabel.uppercased())
                    .font(.system(size: 9.5, weight: .heavy, design: .rounded))
                    .tracking(0.6)
                    .foregroundColor(.white)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 4)
                    .background(Capsule().fill(accent))
                Spacer()
                if let tag = data.pills.first {
                    Text(tag)
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundColor(style.secondaryText)
                }
            }
        }
        .onAppear {
            stamped = false
            withAnimation(.spring(response: 0.48, dampingFraction: 0.62)) {
                stamped = true
            }
        }
        .id(triggerKey)
    }
}
