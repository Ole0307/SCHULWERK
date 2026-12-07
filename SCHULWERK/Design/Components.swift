import SwiftUI

// MARK: - Seiten

struct SWPage<Content: View>: View {
    var title: String
    var subtitle: String?
    var symbol: String
    var tint: Color
    @ViewBuilder var content: Content
    @Environment(\.colorScheme) private var scheme

    init(title: String, subtitle: String? = nil, symbol: String, tint: Color = .accentColor, @ViewBuilder content: () -> Content) {
        self.title = title
        self.subtitle = subtitle
        self.symbol = symbol
        self.tint = tint
        self.content = content()
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: SWSpacing.lg) {
                SWPageHeader(title: title, subtitle: subtitle, symbol: symbol, tint: tint)
                content
            }
            .padding(.horizontal, SWSpacing.xl)
            .padding(.vertical, SWSpacing.lg)
            .frame(maxWidth: 1440, alignment: .leading)
            .frame(maxWidth: .infinity, alignment: .center)
        }
        .background(Color.swCanvas)
    }
}

struct SWPageHeader<Actions: View>: View {
    var title: String
    var subtitle: String?
    var symbol: String
    var tint: Color
    @ViewBuilder var actions: Actions

    init(title: String, subtitle: String? = nil, symbol: String, tint: Color = .accentColor, @ViewBuilder actions: () -> Actions) {
        self.title = title
        self.subtitle = subtitle
        self.symbol = symbol
        self.tint = tint
        self.actions = actions()
    }

    var body: some View {
        HStack(alignment: .center, spacing: SWSpacing.md) {
            ZStack {
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(tint.opacity(0.12))
                Image(systemName: symbol)
                    .font(.system(size: 19, weight: .semibold))
                    .foregroundStyle(tint)
            }
            .frame(width: 42, height: 42)

            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(SWFont.pageTitle)
                    .foregroundStyle(.primary)
                if let subtitle, !subtitle.isEmpty {
                    Text(subtitle)
                        .font(SWFont.secondary)
                        .foregroundStyle(.secondary)
                }
            }
            Spacer(minLength: SWSpacing.md)
            actions
        }
    }
}

extension SWPageHeader where Actions == EmptyView {
    init(title: String, subtitle: String? = nil, symbol: String, tint: Color = .accentColor) {
        self.init(title: title, subtitle: subtitle, symbol: symbol, tint: tint) { EmptyView() }
    }
}

// MARK: - Karten

struct SWCard<Content: View>: View {
    var title: String?
    var symbol: String?
    var tint: Color
    var padding: CGFloat
    @ViewBuilder var content: Content

    init(_ title: String? = nil, symbol: String? = nil, tint: Color = .secondary, padding: CGFloat = SWSpacing.lg, @ViewBuilder content: () -> Content) {
        self.title = title
        self.symbol = symbol
        self.tint = tint
        self.padding = padding
        self.content = content()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: SWSpacing.md) {
            if let title {
                HStack(spacing: SWSpacing.xs) {
                    if let symbol {
                        Image(systemName: symbol)
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(tint)
                    }
                    Text(title)
                        .font(SWFont.sectionTitle)
                        .foregroundStyle(.primary)
                }
            }
            content
        }
        .padding(padding)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.swSurface, in: RoundedRectangle(cornerRadius: SWRadius.lg, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: SWRadius.lg, style: .continuous)
                .strokeBorder(Color.swStroke, lineWidth: 1)
        )
        .shadow(color: .black.opacity(0.045), radius: 8, x: 0, y: 3)
    }
}

struct SWSectionTitle: View {
    var title: String
    var subtitle: String?
    var action: (() -> Void)?
    var actionTitle: String?

    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(SWFont.sectionTitle)
                if let subtitle {
                    Text(subtitle)
                        .font(SWFont.caption)
                        .foregroundStyle(.secondary)
                }
            }
            Spacer()
            if let action, let actionTitle {
                Button(actionTitle, action: action)
                    .buttonStyle(.link)
                    .font(SWFont.caption)
            }
        }
    }
}

// MARK: - Badges

struct SWBadge: View {
    var text: String
    var tint: Color = .secondary
    var filled: Bool = false
    var symbol: String?

    var body: some View {
        HStack(spacing: 3) {
            if let symbol {
                Image(systemName: symbol).font(.system(size: 9, weight: .bold))
            }
            Text(text)
                .font(.system(size: 10, weight: .semibold))
        }
        .padding(.horizontal, 7)
        .padding(.vertical, 3)
        .foregroundStyle(filled ? Color.white : tint)
        .background(filled ? tint : tint.opacity(0.12), in: Capsule())
    }
}

struct SWTag: View {
    var text: String
    var tint: Color = .accentColor

    var body: some View {
        Text(text)
            .font(.system(size: 10, weight: .medium))
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .background(Color.swInset, in: Capsule())
            .foregroundStyle(.secondary)
    }
}

struct SWGradeBadge: View {
    var grade: Double?
    var system: GradeSystem
    var size: CGFloat = 30

    var body: some View {
        let color = grade.map(GradeColor.color(for:)) ?? .secondary
        Text(GradingEngine.display(grade, system: system))
            .font(.system(size: size * 0.4, weight: .semibold, design: .rounded))
            .foregroundStyle(grade == nil ? Color.secondary : color)
            .frame(width: size, height: size)
            .background(color.opacity(grade == nil ? 0.08 : 0.13), in: RoundedRectangle(cornerRadius: size * 0.3, style: .continuous))
    }
}

struct SWStatusDot: View {
    var color: Color
    var size: CGFloat = 7
    var body: some View {
        Circle()
            .fill(color)
            .frame(width: size, height: size)
    }
}

// MARK: - Buttons

struct SWPrimaryButtonStyle: ButtonStyle {
    var tint: Color = .accentColor

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(SWFont.bodyStrong)
            .foregroundStyle(.white)
            .padding(.horizontal, SWSpacing.md)
            .padding(.vertical, 7)
            .background(
                RoundedRectangle(cornerRadius: SWRadius.sm, style: .continuous)
                    .fill(tint.opacity(configuration.isPressed ? 0.8 : 1))
            )
            .shadow(color: tint.opacity(0.25), radius: 5, x: 0, y: 2)
            .opacity(configuration.isPressed ? 0.9 : 1)
            .scaleEffect(configuration.isPressed ? 0.985 : 1)
            .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
    }
}

struct SWSecondaryButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(SWFont.bodyStrong)
            .foregroundStyle(.primary)
            .padding(.horizontal, SWSpacing.md)
            .padding(.vertical, 7)
            .background(
                RoundedRectangle(cornerRadius: SWRadius.sm, style: .continuous)
                    .fill(Color.swSurface)
            )
            .overlay(
                RoundedRectangle(cornerRadius: SWRadius.sm, style: .continuous)
                    .strokeBorder(Color.swStroke, lineWidth: 1)
            )
            .opacity(configuration.isPressed ? 0.75 : 1)
            .scaleEffect(configuration.isPressed ? 0.985 : 1)
            .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
    }
}

struct SWIconButton: View {
    var symbol: String
    var help: String
    var tint: Color = .secondary
    var action: () -> Void

    @State private var hovered = false

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(tint)
                .frame(width: 26, height: 26)
                .background(hovered ? Color.swInset : Color.clear, in: RoundedRectangle(cornerRadius: SWRadius.xs, style: .continuous))
        }
        .buttonStyle(.plain)
        .help(help)
        .onHover { hovered = $0 }
    }
}

struct SWFilterChip: View {
    var title: String
    var isSelected: Bool
    var count: Int?
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 5) {
                Text(title)
                    .font(.system(size: 11, weight: isSelected ? .semibold : .medium))
                if let count, count > 0 {
                    Text("\(count)")
                        .font(.system(size: 9, weight: .bold))
                        .foregroundStyle(isSelected ? Color.white.opacity(0.85) : .secondary)
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .foregroundStyle(isSelected ? Color.white : Color.primary)
            .background(isSelected ? Color.accentColor : Color.swSurface, in: Capsule())
            .overlay(Capsule().strokeBorder(isSelected ? Color.clear : Color.swStroke, lineWidth: 1))
        }
        .buttonStyle(.plain)
        .animation(.easeOut(duration: 0.15), value: isSelected)
    }
}

// MARK: - Zustände

struct SWEmptyState: View {
    var symbol: String
    var title: String
    var message: String
    var actionTitle: String?
    var action: (() -> Void)?

    var body: some View {
        VStack(spacing: SWSpacing.sm) {
            Image(systemName: symbol)
                .font(.system(size: 28, weight: .light))
                .foregroundStyle(.tertiary)
                .padding(.bottom, 2)
            Text(title)
                .font(SWFont.bodyStrong)
                .foregroundStyle(.primary)
            Text(message)
                .font(SWFont.secondary)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 340)
            if let actionTitle, let action {
                Button(actionTitle, action: action)
                    .buttonStyle(SWPrimaryButtonStyle())
                    .padding(.top, 4)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, SWSpacing.xl)
    }
}

struct SWProgressBar: View {
    var value: Double
    var tint: Color = .accentColor
    var height: CGFloat = 6

    var body: some View {
        GeometryReader { proxy in
            ZStack(alignment: .leading) {
                Capsule().fill(Color.swInset)
                Capsule()
                    .fill(tint)
                    .frame(width: max(0, min(1, value)) * proxy.size.width)
            }
        }
        .frame(height: height)
    }
}

struct SWRing: View {
    var progress: Double
    var tint: Color = .accentColor
    var lineWidth: CGFloat = 7
    var label: String?
    var sublabel: String?

    var body: some View {
        ZStack {
            Circle()
                .stroke(Color.swInset, lineWidth: lineWidth)
            Circle()
                .trim(from: 0, to: max(0.001, min(1, progress)))
                .stroke(tint, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                .rotationEffect(.degrees(-90))
                .animation(.easeInOut(duration: 0.5), value: progress)
            VStack(spacing: 0) {
                if let label {
                    Text(label)
                        .font(.system(size: 18, weight: .semibold, design: .rounded))
                }
                if let sublabel {
                    Text(sublabel)
                        .font(.system(size: 9, weight: .medium))
                        .foregroundStyle(.secondary)
                }
            }
        }
    }
}

// MARK: - Formulare

struct SWFormRow<Content: View>: View {
    var title: String
    var note: String?
    @ViewBuilder var content: Content

    init(_ title: String, note: String? = nil, @ViewBuilder content: () -> Content) {
        self.title = title
        self.note = note
        self.content = content()
    }

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: SWSpacing.md) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(SWFont.body)
                if let note {
                    Text(note)
                        .font(SWFont.caption)
                        .foregroundStyle(.secondary)
                }
            }
            Spacer(minLength: SWSpacing.md)
            content
                .frame(maxWidth: 280, alignment: .trailing)
        }
        .padding(.vertical, 3)
    }
}

struct SWStatTile: View {
    var label: String
    var value: String
    var note: String?
    var symbol: String
    var tint: Color = .accentColor

    var body: some View {
        VStack(alignment: .leading, spacing: SWSpacing.xs) {
            HStack(spacing: 5) {
                Image(systemName: symbol)
                    .font(.system(size: 10, weight: .semibold))
                Text(label)
                    .font(SWFont.caption)
                    .lineLimit(1)
                Spacer(minLength: 0)
            }
            .foregroundStyle(.secondary)

            Text(value)
                .font(.system(size: 21, weight: .semibold, design: .rounded))
                .foregroundStyle(.primary)
                .lineLimit(1)
                .minimumScaleFactor(0.7)

            if let note {
                Text(note)
                    .font(SWFont.tiny)
                    .foregroundStyle(.tertiary)
                    .lineLimit(1)
            }
        }
        .padding(SWSpacing.md)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.swSurface, in: RoundedRectangle(cornerRadius: SWRadius.md, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: SWRadius.md, style: .continuous)
                .strokeBorder(Color.swStroke, lineWidth: 1)
        )
        .overlay(alignment: .topLeading) {
            Capsule()
                .fill(tint)
                .frame(width: 3, height: 16)
                .padding(.leading, 0)
                .offset(x: 0, y: SWSpacing.md)
                .opacity(0.85)
        }
    }
}

struct SWToolbarDivider: View {
    var body: some View {
        Rectangle()
            .fill(Color.swStroke)
            .frame(width: 1, height: 16)
    }
}
