import SwiftUI

/// The shared controls, in the shapes of just UI (docs/design.md, sections 4, 6 and 8). The Windows/Linux app has the
/// same ones in `Styles/Controls.axaml`, with the same sizes. Inputs, switches, menus and windows have their own files.
///

// MARK: - Sizes and movement

enum CPControl {
    /// The normal height of a button or field, and the one for toolbars and tight rows.
    static let height: CGFloat = 40, small: CGFloat = 32
    static let fieldRadius: CGFloat = 12, menuRadius: CGFloat = 18
}

extension CPMotion {
    /// just UI's curve: quick at first, then settling. Hover and corners.
    static let hover = Animation.timingCurve(0.16, 1, 0.3, 1, duration: 0.35)
    static let press = Animation.timingCurve(0.16, 1, 0.3, 1, duration: 0.2)
}

extension AnyTransition {
    /// A new page rises 10 pt as it fades in, and the old one leaves at once. With "Reduce motion" it only fades.
    static func cpPage(still: Bool) -> AnyTransition {
        still ? .opacity : .asymmetric(insertion: .offset(y: 10).combined(with: .opacity), removal: .identity)
    }
}

/// Rows of a list fade in and out, and the others close up, when what is in the list changes. Each row
/// also needs `.transition(.opacity)`.
private struct CPListMotion<ID: Equatable>: ViewModifier {
    let ids: [ID]
    @Environment(\.accessibilityReduceMotion) private var still

    func body(content: Content) -> some View { content.animation(still ? .linear(duration: 0.15) : CPMotion.hover, value: ids) }
}

extension View {
    func cpListMotion<ID: Equatable>(_ ids: [ID]) -> some View { modifier(CPListMotion(ids: ids)) }
}

/// A short left-and-right shake: "this one can't be chosen". Driven by a counter that goes up by 1.
struct ShakeEffect: GeometryEffect {
    var travel: CGFloat = 6
    var shakes: CGFloat
    var animatableData: CGFloat {
        get { shakes }
        set { shakes = newValue }
    }
    func effectValue(size: CGSize) -> ProjectionTransform {
        ProjectionTransform(CGAffineTransform(translationX: travel * sin(shakes * .pi * 4), y: 0))
    }
}

/// Where the keyboard is: a 2 pt ring, 2 pt away from the control. Rows that nearly touch have no room for that, so there it lies on their edge.
private struct CPFocusRing<S: InsettableShape>: ViewModifier {
    let shape: S
    let on: Bool
    let inside: Bool
    func body(content: Content) -> some View {
        content.overlay {
            if on { shape.inset(by: inside ? 0 : -4).strokeBorder(CPColor.focus, lineWidth: 2).allowsHitTesting(false) }
        }
    }
}

extension View {
    func cpFocusRing<S: InsettableShape>(_ shape: S, on: Bool, inside: Bool = false) -> some View { modifier(CPFocusRing(shape: shape, on: on, inside: inside)) }
}

/// The pill: half circles at both ends, like `border-radius: 999px`. macOS's own softer ends leave a flat line in a thin outline.
nonisolated let CPPill = Capsule(style: .circular)

// MARK: - Button

/// Primary: the one main button of a screen or card. Danger: deletes or stops something. Everything else: secondary.
enum CPButtonVariant { case primary, secondary, danger }

enum CPButtonSize {
    /// `lg` is the header's Start / Stop: as high as the step bar's buttons.
    case sm, md, lg

    var height: CGFloat { self == .sm ? CPControl.small : self == .lg ? 44 : CPControl.height }
    var hPad: CGFloat { self == .sm ? 14 : 20 }
    func font(_ v: CPButtonVariant) -> Font { CPFont.text(self == .sm ? 13 : 14, weight: v == .primary ? .bold : .medium) }
}

/// A `ButtonStyle`, not a wrapper view, so it works with `Label`, `.disabled`, spinners: anything a plain `Button` does.
struct CPButtonStyle: ButtonStyle {
    var variant: CPButtonVariant = .secondary
    var size: CPButtonSize = .md
    var block: Bool = false
    /// It is doing its work: a turning ring before the words, and not faded, because it isn't switched off.
    var busy: Bool = false

    func makeBody(configuration: Configuration) -> some View {
        // Destructive-role buttons read as danger unless a variant was chosen explicitly.
        let v: CPButtonVariant = configuration.role == .destructive && variant == .secondary ? .danger : variant
        CPButtonBody(configuration: configuration, variant: v, size: size, block: block, busy: busy)
    }

    /// App-wide default for any Button that doesn't pick a style itself.
    static let appDefault = CPButtonStyle()
}

private struct CPButtonBody: View {
    let configuration: ButtonStyleConfiguration
    let variant: CPButtonVariant
    let size: CPButtonSize
    let block: Bool
    let busy: Bool
    @State private var hovering = false
    @State private var shakes: CGFloat = 0
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.isFocused) private var isFocused
    @Environment(\.accessibilityReduceMotion) private var still

    private var lit: Bool { hovering && isEnabled }

    var body: some View {
        HStack(spacing: 8) {
            if busy { CPSpinner(size: size == .sm ? 14 : 16) }
            configuration.label
        }
            .font(size.font(variant))
            .foregroundStyle(fg)
            .lineLimit(1)
            .padding(.horizontal, size.hPad)
            .frame(height: size.height)
            .frame(maxWidth: block ? .infinity : nil)
            .background(bg, in: CPPill)
            .overlay(CPPill.strokeBorder(border, lineWidth: border == .clear ? 0 : 1))
            .cpFocusRing(CPPill, on: isFocused)
            .contentShape(CPPill)
            .opacity(isEnabled || busy ? 1 : 0.4)
            .scaleEffect(configuration.isPressed && !still ? 0.98 : 1)
            .modifier(WhooshEffect(travel: block || still ? 0 : 0.014, progress: shakes))
            .offset(y: lit && !configuration.isPressed && !still ? -1 : 0)
            .onHover { hovering = $0 }
            .onChange(of: configuration.isPressed) { _, pressed in
                if pressed { withAnimation(CPMotion.whoosh) { shakes += 1 } }
            }
            .animation(CPMotion.hover, value: hovering)
            .animation(CPMotion.press, value: configuration.isPressed)
    }

    private var fg: Color {
        switch variant {
        case .primary: CPColor.onAccent
        case .secondary: CPColor.ink
        case .danger: CPColor.onDanger
        }
    }

    private var bg: Color {
        switch variant {
        case .primary: configuration.isPressed ? CPColor.accentPress : (lit ? CPColor.accentHover : CPColor.accent)
        case .secondary: lit ? CPColor.surface4 : CPColor.surface3
        case .danger: lit ? CPColor.dangerHover : CPColor.danger
        }
    }

    private var border: Color {
        switch variant {
        case .primary: .clear
        case .secondary: lit ? CPColor.lineStrong : CPColor.line
        case .danger: CPColor.dangerLine
        }
    }
}

extension View {
    /// `busy` shows the ring and stops a second press.
    func cpButton(_ variant: CPButtonVariant = .secondary, size: CPButtonSize = .md, block: Bool = false, busy: Bool = false) -> some View {
        buttonStyle(CPButtonStyle(variant: variant, size: size, block: block, busy: busy)).disabled(busy)
    }
}

extension View {
    /// The look every plain `Button`, `Toggle`, text field and `LabeledContent` gets when it doesn't choose one. Set once per window.
    /// The system's own focus glow is off because each of our controls draws its ring.
    func cpControls() -> some View {
        buttonStyle(CPButtonStyle.appDefault).toggleStyle(.cp).textFieldStyle(.cp).labeledContentStyle(CPFactStyle()).focusEffectDisabled()
    }
}

/// just UI's Spinner: a thin ring with one bright quarter, once round in 0.8 s. In the colour of the words beside it.
struct CPSpinner: View {
    var size: CGFloat = 28
    @Environment(\.accessibilityReduceMotion) private var still

    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 30)) { t in
            let turn = t.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 0.8) / 0.8
            ZStack {
                Circle().inset(by: 1).stroke(lineWidth: 2).opacity(0.2)
                Circle().inset(by: 1).trim(from: 0.625, to: 0.875).stroke(lineWidth: 2)
                    .rotationEffect(.degrees(still ? 0 : turn * 360))
                    .opacity(still ? 0.4 + 0.6 * abs(turn * 2 - 1) : 1)      // "Reduce motion": it only fades
            }
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)      // the button's words already say it
    }
}

// MARK: - Field

/// Label, control, then the help line or the error with its icon.
struct CPField<Content: View>: View {
    let label: String
    var hint: String?
    var error: String?
    @ViewBuilder var content: () -> Content

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(label)
                .font(CPFont.text(12, weight: .medium))
                .foregroundStyle(CPColor.inkDim)
            content()
                .environment(\.cpInvalid, error != nil)
            if let error {
                Label(error, icon: "alert")
                    .font(CPFont.text(12))
                    .foregroundStyle(CPColor.badSoft)
                    .fixedSize(horizontal: false, vertical: true)
            } else if let hint {
                Text(hint)
                    .font(CPFont.text(12))
                    .foregroundStyle(CPColor.inkFaint)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}

// MARK: - Banner

enum CPTone {
    case neutral, accent, ok, warn, bad, info

    var fg: Color {
        switch self {
        case .neutral: CPColor.inkDim
        case .accent: CPColor.accentSoft
        case .ok: CPColor.okSoft
        case .warn: CPColor.warnSoft
        case .bad: CPColor.badSoft
        case .info: CPColor.infoSoft
        }
    }
    var bg: Color {
        switch self {
        case .neutral: CPColor.surface3
        case .accent: CPColor.accentMuted
        case .ok: CPColor.ok.opacity(0.12)
        case .warn: CPColor.warn.opacity(0.12)
        case .bad: CPColor.bad.opacity(0.12)
        case .info: CPColor.info.opacity(0.12)
        }
    }
    var line: Color { fg.opacity(0.35) }
    var glyph: String {
        switch self {
        case .neutral: "info"
        case .accent: "sparkle"
        case .ok: "check-circle"
        case .warn: "alert"
        case .bad: "alert-octagon"
        case .info: "info"
        }
    }
}

/// just UI's Alert (something went wrong) and Notice (good to know): what happened, what to do, and a button if one helps.
struct CPBanner<Actions: View>: View {
    var tone: CPTone = .neutral
    var title: String?
    var icon: String?
    var message: String?
    /// Several buttons stand under the words, so none of them is cut short.
    var below = false
    @ViewBuilder var actions: () -> Actions

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Image(icon: icon ?? tone.glyph)
                .font(.system(size: 16))
                .foregroundStyle(tone.fg)
                .padding(.top, 1)
            VStack(alignment: .leading, spacing: 2) {
                if let title {
                    Text(title)
                        .font(CPFont.text(13, weight: .semibold))
                        .foregroundStyle(CPColor.ink)
                        .fixedSize(horizontal: false, vertical: true)
                }
                if let message {
                    Text(message)
                        .font(CPFont.text(12))
                        .foregroundStyle(CPColor.inkDim)
                        .fixedSize(horizontal: false, vertical: true)
                }
                if below { actions().padding(.top, 8) }
            }
            Spacer(minLength: 0)
            if !below { actions() }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .background(tone.bg, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(tone.line, lineWidth: 1))
    }
}

extension CPBanner where Actions == EmptyView {
    init(tone: CPTone = .neutral, title: String? = nil, icon: String? = nil, message: String? = nil) {
        self.init(tone: tone, title: title, icon: icon, message: message) { EmptyView() }
    }
}

// MARK: - Empty state

/// A dashed box: what goes here, and one button that puts it there.
struct CPEmptyState<Action: View>: View {
    var icon: String = "package"
    let title: String
    var message: String?
    var tone: CPTone = .neutral
    var compact: Bool = false
    @ViewBuilder var action: () -> Action

    var body: some View {
        VStack(spacing: compact ? 8 : 12) {
            Image(icon: icon)
                .font(.system(size: compact ? 20 : 26))
                .foregroundStyle(tone == .neutral ? CPColor.inkFaint : tone.fg)
            Text(title)
                .font(CPFont.display(compact ? 14 : 16, weight: .semibold))
                .foregroundStyle(CPColor.ink)
                .multilineTextAlignment(.center)
            if let message {
                Text(message)
                    .font(CPFont.text(12))
                    .foregroundStyle(CPColor.inkFaint)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: 340)
                    .fixedSize(horizontal: false, vertical: true)
            }
            action()
        }
        .padding(.horizontal, 24)
        .padding(.vertical, compact ? 20 : 40)
        .frame(maxWidth: .infinity)
        .overlay {
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .strokeBorder(CPColor.lineStrong, style: StrokeStyle(lineWidth: 1, dash: [6, 5]))
        }
    }
}

extension CPEmptyState where Action == EmptyView {
    init(icon: String = "package", title: String, message: String? = nil, tone: CPTone = .neutral, compact: Bool = false) {
        self.init(icon: icon, title: title, message: message, tone: tone, compact: compact) { EmptyView() }
    }
}

// MARK: - State block

enum CPState { case loading, empty, error, offline }

/// Grey bars where the rows will be, so a list doesn't jump when it arrives. They breathe slowly, one after the other.
struct CPSkeleton: View {
    var rows = 4
    @State private var dim = false
    @Environment(\.accessibilityReduceMotion) private var still

    var body: some View {
        VStack(spacing: 6) {
            ForEach(0..<rows, id: \.self) { i in
                HStack(spacing: 12) {
                    VStack(alignment: .leading, spacing: 8) {
                        RoundedRectangle(cornerRadius: 7).fill(CPColor.surface4).frame(width: i % 2 == 0 ? 180 : 140, height: 14)
                        RoundedRectangle(cornerRadius: 5.5).fill(CPColor.surface3).frame(width: i % 2 == 0 ? 260 : 300, height: 11)
                    }
                    Spacer(minLength: 0)
                }
                .padding(.horizontal, 18).frame(height: 57)
                .background(CPColor.surface2, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                .opacity(dim ? 0.45 : 1)
                .animation(still ? nil : .easeInOut(duration: 1.2).repeatForever().delay(Double(i) * 0.12), value: dim)
            }
        }
        .onAppear { dim = !still }
        .accessibilityElement()
    }
}

/// One component for loading, empty, error and "the server is off".
struct CPStateBlock: View {
    let state: CPState
    var title: String?
    var message: String?
    var compact: Bool = false
    var onRetry: (() -> Void)?

    var body: some View {
        switch state {
        case .loading:
            CPSkeleton(rows: compact ? 2 : 4).accessibilityLabel(title ?? "Loading…")
        case .error:
            CPEmptyState(icon: "alert-octagon", title: title ?? "Something went wrong", message: message, tone: .bad, compact: compact) {
                if let onRetry {
                    Button("Try again", icon: "refresh", action: onRetry)
                        .cpButton(.secondary)
                }
            }
        case .offline:
            CPEmptyState(icon: "power", title: title ?? "Server isn't running", message: message ?? "Start the server to see this.", tone: .warn, compact: compact)
        case .empty:
            CPEmptyState(title: title ?? "Nothing here yet", message: message, compact: compact)
        }
    }
}


/// Underline tab bar (`ui.tsx` `Tabs`): icon + label, accent underline on
/// the active tab. Generic over the tab id.
struct CPTabBar<ID: Hashable>: View {
    let tabs: [(id: ID, label: String, symbol: String)]
    @Binding var selection: ID

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 2) {
                ForEach(tabs, id: \.id) { tab in
                    let active = tab.id == selection
                    Button { withAnimation(CPMotion.fast) { selection = tab.id } } label: {
                        HStack(spacing: 6) {
                            Image(icon: tab.symbol).font(.system(size: 11, weight: .medium))
                            Text(tab.label).font(CPFont.text(12, weight: .medium))
                        }
                        .foregroundStyle(active ? CPColor.ink : CPColor.inkFaint)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 9)
                        .overlay(alignment: .bottom) {
                            Rectangle().fill(active ? CPColor.accent : .clear).frame(height: 2)
                        }
                        .contentShape(Rectangle())
                    }
                    .cpPlain()
                    .accessibilityAddTraits(active ? .isSelected : [])
                }
            }
        }
    }
}

/// Title and explanation on the left, a control on the right. For an on/off setting use `CPSwitchRow`.
struct CPSettingRow<Control: View>: View {
    let title: String
    var hint: String?
    var divider = true
    @ViewBuilder var control: () -> Control

    var body: some View {
        VStack(spacing: 0) {
            if divider { Rectangle().fill(CPColor.lineSoft).frame(height: 1).padding(.bottom, 12) }
            HStack(alignment: .center, spacing: 14) {
                CPRowText(title: title, hint: hint)
                Spacer(minLength: 12)
                control()
            }
        }
    }
}

struct CPRowText: View {
    let title: String
    var hint: String?
    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title).font(CPFont.text(14)).foregroundStyle(CPColor.ink)
            if let hint {
                Text(hint).font(CPFont.text(12)).foregroundStyle(CPColor.inkFaint)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .multilineTextAlignment(.leading)
    }
}

// MARK: - Tap feedback for plain buttons

/// For icon buttons, tabs, rows and tiles, which draw their own background: grows a touch on hover, dips on press, swells
/// slightly when clicked, and shows where the keyboard is.
struct CPTapStyle: ButtonStyle {
    var hoverScale: CGFloat = 1.06
    var shake = true
    /// The corners of what the button draws, for the focus ring.
    var radius: CGFloat = 12
    /// When they are not all the same.
    var corners: RectangleCornerRadii?
    var ringInside = false
    func makeBody(configuration: Configuration) -> some View {
        CPTapBody(configuration: configuration, hoverScale: hoverScale, shake: shake, radius: radius, corners: corners, ringInside: ringInside)
    }
}

private struct CPTapBody: View {
    let configuration: ButtonStyleConfiguration
    let hoverScale: CGFloat
    let shake: Bool
    let radius: CGFloat
    let corners: RectangleCornerRadii?
    let ringInside: Bool
    @State private var hovering = false
    @State private var shakes: CGFloat = 0
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.isFocused) private var isFocused
    @Environment(\.accessibilityReduceMotion) private var still

    var body: some View {
        configuration.label
            .cpFocusRing(RoundedRectangle(cornerRadius: radius, style: .continuous), on: isFocused && corners == nil)
            .cpFocusRing(UnevenRoundedRectangle(cornerRadii: corners ?? .init(), style: .circular), on: isFocused && corners != nil, inside: ringInside)
            .opacity(isEnabled ? 1 : 0.4)
            .scaleEffect(still ? 1 : configuration.isPressed ? 0.98 : (hovering && isEnabled ? hoverScale : 1))
            .modifier(WhooshEffect(travel: still ? 0 : 0.014, progress: shakes))
            .onHover { hovering = $0 }
            .onChange(of: configuration.isPressed) { _, pressed in
                if pressed && shake { withAnimation(CPMotion.whoosh) { shakes += 1 } }
            }
            .animation(CPMotion.hover, value: hovering)
            .animation(CPMotion.press, value: configuration.isPressed)
    }
}

extension View {
    /// Hover grow, press dip and a slight swell on click.
    func cpTap(hoverScale: CGFloat = 1.06, shake: Bool = true, radius: CGFloat = 12) -> some View {
        buttonStyle(CPTapStyle(hoverScale: hoverScale, shake: shake, radius: radius))
    }
    /// Draws nothing but the focus ring: for rows and cards that have their own look.
    func cpPlain(radius: CGFloat = 12) -> some View { cpTap(hoverScale: 1, shake: false, radius: radius) }
    /// The same for the corner game. `ringInside`: for rows too close together for a ring around them.
    func cpPlain(corners: RectangleCornerRadii, ringInside: Bool = false) -> some View {
        buttonStyle(CPTapStyle(hoverScale: 1, shake: false, corners: corners, ringInside: ringInside))
    }
}


// MARK: - Whoosh

extension CPMotion {
    /// Slow, smooth, non-linear: eases in, glides, eases out.
    static let whoosh = Animation.timingCurve(0.45, 0.0, 0.2, 1.0, duration: 0.8)
}

/// One soft, slow swell (a slight zoom in and back, no movement), driven by a counter that goes up by 1 per click.
/// While the counter moves from n to n+1 the scale rises smoothly and returns to exactly 1.
struct WhooshEffect: GeometryEffect {
    var travel: CGFloat   // peak growth, e.g. 0.015 = 1.5 %
    var progress: CGFloat
    var animatableData: CGFloat {
        get { progress }
        set { progress = newValue }
    }
    func effectValue(size: CGSize) -> ProjectionTransform {
        let frac = progress - progress.rounded(.down)
        let k = 1 + travel * sin(frac * .pi)
        let t = CGAffineTransform(translationX: size.width / 2, y: size.height / 2)
            .scaledBy(x: k, y: k)
            .translatedBy(x: -size.width / 2, y: -size.height / 2)
        return ProjectionTransform(t)
    }
}
