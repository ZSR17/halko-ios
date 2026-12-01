import ActivityKit
import HalkoCore
import SwiftUI
import WidgetKit

// The session in progress outside the app, on the lock screen of every iPhone and in the Dynamic Island. During a
// rest: its countdown (an absolute end: the same as in the app and on the watch), what comes next, −15 s, Skip,
// +15 s. Else the set to do and Validate the set, with the values shown (to change them, a tap opens the session).
// The rest is shown until its end only (the content is stale from then), even if the app could not say so in time.
struct SessionLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: SessionActivityAttributes.self) { context in
            SessionActivityView(context: context)
                .widgetURL(SessionActivityAttributes.sessionURL)
        } dynamicIsland: { context in
            let state = SessionGlimpse(context: context)
            return DynamicIsland {
                // Away from the rounded corners of the island open, which cut into the corners of its margins: the
                // texts lower than its top and further in, the buttons further in and higher than its bottom.
                DynamicIslandExpandedRegion(.leading) {
                    ExpandedLeading(state: state)
                        .padding(.top, 8)
                        .padding(.leading, 6)
                }
                DynamicIslandExpandedRegion(.trailing) {
                    ExpandedTrailing(state: state)
                        .padding(.top, 8)
                        .padding(.trailing, 6)
                }
                DynamicIslandExpandedRegion(.bottom) {
                    ExpandedBottom(state: state)
                        .padding(.horizontal, 6)
                        .padding(.bottom, 6)
                }
            } compactLeading: {
                HalkoMark(theme: state.theme)
                    .frame(width: 18, height: 18)
            } compactTrailing: {
                if let timer = state.timer {
                    TimerTime(timer: timer)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(timer.tint)
                        .multilineTextAlignment(.trailing)
                        .frame(maxWidth: 52)
                } else if let rest = state.rest {
                    Countdown(end: rest.end)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Color(.rest))
                        .multilineTextAlignment(.trailing)
                        .frame(maxWidth: 52)
                } else if let set = state.content.set {
                    Text(verbatim: set)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(state.theme.color)
                        .lineLimit(1)
                }
            } minimal: {
                if let timer = state.timer {
                    TimerTime(timer: timer)
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(timer.tint)
                        .multilineTextAlignment(.trailing)
                        .frame(maxWidth: 40)
                } else if let rest = state.rest {
                    Countdown(end: rest.end)
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(Color(.rest))
                        .multilineTextAlignment(.trailing)
                        .frame(maxWidth: 40)
                } else {
                    HalkoMark(theme: state.theme)
                        .frame(width: 16, height: 16)
                }
            }
            .keylineTint(state.theme.color)
            .widgetURL(SessionActivityAttributes.sessionURL)
        }
        // The watch's Smart Stack, and CarPlay.
        .supplementalActivityFamilies([.small])
    }
}

// The timer of a set as it is when drawn: the app, or the end of its stale date, has it drawn again at each change.
struct TimerGlimpse {
    let content: SessionActivityAttributes.ContentState.Timer
    let isWaiting: Bool
    let isOver: Bool
    let theme: ThemeColor

    init(_ content: SessionActivityAttributes.ContentState.Timer, at date: Date, theme: ThemeColor) {
        self.content = content
        self.theme = theme
        isWaiting = date < content.startsAt
        isOver = !isWaiting && (content.targetEnd.map { date >= $0 } ?? false)
    }

    var title: String {
        isWaiting ? content.waitTitle : isOver ? content.overTitle : content.holdTitle
    }

    var tint: Color {
        isWaiting && content.isPause ? Color(.rest) : theme.color
    }
}

// What a content shows, once its rest is known to be over or not.
struct SessionGlimpse {
    struct Rest {
        let end: Date
        let totalS: Int
    }

    let content: SessionActivityAttributes.ContentState
    let startedAt: Date
    let rest: Rest?
    let timer: TimerGlimpse?
    // The color chosen in the app's settings.
    let theme: ThemeColor

    init(context: ActivityViewContext<SessionActivityAttributes>) {
        content = context.state
        startedAt = context.attributes.startedAt
        rest = context.isStale ? nil : context.state.restEndsAt.map { Rest(end: $0, totalS: context.state.restTotalS) }
        let theme = ThemeColor(stored: context.state.theme)
        self.theme = theme
        timer = context.state.timer.map { TimerGlimpse($0, at: .now, theme: theme) }
    }

    var allDone: Bool {
        content.exercise == nil
    }

    // "Set 3 · 80 kg × 8".
    var setText: String? {
        guard let set = content.set else { return nil }
        guard let values = content.values else { return set }
        return "\(set) · \(values)"
    }
}

// Lock screen, and the watch's Smart Stack.
private struct SessionActivityView: View {
    let context: ActivityViewContext<SessionActivityAttributes>
    @Environment(\.activityFamily) private var family

    var body: some View {
        let state = SessionGlimpse(context: context)
        switch family {
        case .small:
            SmallView(state: state)
                .padding(8)
        default:
            LockScreenView(state: state)
                .padding(14)
        }
    }
}

private struct LockScreenView: View {
    let state: SessionGlimpse

    var body: some View {
        // At most 160 pt high, buttons included.
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .top, spacing: 12) {
                Headline(state: state, size: .largeTitle)
                Spacer(minLength: 0)
                VStack(alignment: .trailing, spacing: 2) {
                    if let exercise = state.content.exercise {
                        Text(verbatim: exercise)
                            .font(.headline)
                            .lineLimit(2)
                            .multilineTextAlignment(.trailing)
                    }
                    if state.rest != nil, let next = state.setText {
                        Text("Next: \(next)")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                            .multilineTextAlignment(.trailing)
                    }
                    SessionLine(state: state)
                }
                .multilineTextAlignment(.trailing)
            }
            if let timer = state.timer {
                TimerButtons(timer: timer)
            } else if let rest = state.rest {
                RestProgress(rest: rest)
                RestButtons()
            } else if !state.allDone {
                SetButtons(usesTimer: state.content.usesTimer == true, theme: state.theme)
            }
        }
    }
}

// The rest's countdown, or the set to do, or the end: a small title above a big text.
private struct Headline: View {
    let state: SessionGlimpse
    let size: Font.TextStyle

    // The time of a rest or of a timer: in the island open, as big as the values of a set, no taller, for the buttons
    // to fit under it.
    private var timeSize: Font.TextStyle {
        size == .title ? .title3 : size
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if let timer = state.timer {
                Text(verbatim: timer.title)
                    .font(.caption.weight(.semibold))
                    .textCase(.uppercase)
                    .foregroundStyle(timer.tint)
                TimerTime(timer: timer)
                    .font(.system(timeSize, weight: .bold))
            } else if let rest = state.rest {
                Text("Rest")
                    .font(.caption.weight(.semibold))
                    .textCase(.uppercase)
                    .foregroundStyle(Color(.rest))
                Countdown(end: rest.end)
                    .font(.system(timeSize, weight: .bold))
            } else if state.allDone {
                Text("All sets done")
                    .font(.headline)
            } else {
                if let set = state.content.set {
                    Text(verbatim: set)
                        .font(.caption.weight(.semibold))
                        .textCase(.uppercase)
                        .foregroundStyle(state.theme.color)
                }
                if let values = state.content.values {
                    Text(verbatim: values)
                        .font(.system(size == .largeTitle ? .title : .title3, weight: .bold))
                        .monospacedDigit()
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                }
            }
        }
        .accessibilityElement(children: .combine)
    }
}

private struct SmallView: View {
    let state: SessionGlimpse

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Headline(state: state, size: .title2)
            if let exercise = state.content.exercise {
                Text(verbatim: exercise)
                    .font(.caption)
                    .lineLimit(1)
            }
            if state.rest != nil, let next = state.setText {
                Text("Next: \(next)")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

private struct ExpandedLeading: View {
    let state: SessionGlimpse

    var body: some View {
        Headline(state: state, size: .title)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}

private struct ExpandedTrailing: View {
    let state: SessionGlimpse

    var body: some View {
        VStack(alignment: .trailing, spacing: 2) {
            // During a rest, the set that comes next: on two lines, as the set to do, for the buttons to fit in the
            // island under them; told as the next one to VoiceOver.
            if state.rest != nil, let next = state.setText {
                VStack(alignment: .trailing, spacing: 2) {
                    if let set = state.content.set {
                        Text(verbatim: set)
                            .font(.subheadline.weight(.semibold))
                    }
                    if let values = state.content.values {
                        Text(verbatim: values)
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(Text("Next: \(next)"))
            } else if let exercise = state.content.exercise {
                Text(verbatim: exercise)
                    .font(.subheadline.weight(.semibold))
                    .lineLimit(2)
                    .multilineTextAlignment(.trailing)
                SessionLine(state: state)
            }
        }
        .multilineTextAlignment(.trailing)
        .frame(maxWidth: .infinity, alignment: .trailing)
        .accessibilityElement(children: .combine)
    }
}

// Under the texts: the buttons of the moment, or, all sets done, the session.
private struct ExpandedBottom: View {
    let state: SessionGlimpse

    var body: some View {
        if let timer = state.timer {
            TimerButtons(timer: timer)
                .padding(.top, 8)
        } else if state.rest != nil {
            RestButtons()
                .padding(.top, 8)
        } else if !state.allDone {
            SetButtons(usesTimer: state.content.usesTimer == true, theme: state.theme)
                .padding(.top, 8)
        } else {
            SessionLine(state: state)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

// "Session 24:12 · ♥ 128".
private struct SessionLine: View {
    let state: SessionGlimpse

    var body: some View {
        HStack(spacing: 6) {
            Text("Session \(Text(timerInterval: state.startedAt...Date.distantFuture, countsDown: false))")
                .monospacedDigit()
            if let heartRate = state.content.heartRate {
                HStack(spacing: 2) {
                    Image(systemName: "heart.fill")
                        .foregroundStyle(.red)
                    Text(verbatim: heartRate.formatted())
                        .monospacedDigit()
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(Text("Heart rate"))
                .accessibilityValue(Text("\(heartRate) beats per minute"))
            }
        }
        .font(.footnote)
        .foregroundStyle(.secondary)
    }
}

// Time left to the end of the wait or to the target, then time held.
private struct TimerTime: View {
    let timer: TimerGlimpse

    var body: some View {
        if timer.isWaiting {
            Countdown(end: timer.content.startsAt)
        } else if !timer.isOver, let end = timer.content.targetEnd {
            Countdown(end: end)
        } else {
            Text(timerInterval: timer.content.startsAt...Date.distantFuture, countsDown: false)
                .monospacedDigit()
                .lineLimit(1)
        }
    }
}

// While waiting (getting in position, changing sides): Cancel and Begin; while holding: Stop.
private struct TimerButtons: View {
    let timer: TimerGlimpse

    var body: some View {
        if timer.isWaiting {
            HStack(spacing: 10) {
                Button(intent: CancelTimerIntent()) {
                    Text("Cancel")
                        .frame(maxWidth: .infinity, minHeight: 44)
                }
                .buttonStyle(.bordered)
                .tint(.white)
                Button(intent: BeginTimerIntent()) {
                    Text("Begin")
                        .foregroundStyle(timer.content.isPause ? Color(.onRest) : timer.theme.onColor)
                        .frame(maxWidth: .infinity, minHeight: 44)
                }
                .buttonStyle(.borderedProminent)
                .tint(timer.tint)
            }
            .font(.subheadline.weight(.semibold))
            .buttonBorderShape(.capsule)
        } else {
            StopButton(timer: timer)
        }
    }
}

// The set to do: validated with the values shown, or, held for a time, its timer started too.
private struct SetButtons: View {
    let usesTimer: Bool
    let theme: ThemeColor

    var body: some View {
        if usesTimer {
            HStack(spacing: 10) {
                Button(intent: ValidateSetIntent()) {
                    Text("Validate")
                        .lineLimit(1)
                        .padding(.horizontal, 8)
                        .frame(minHeight: 44)
                }
                .buttonStyle(.bordered)
                .tint(.white)
                Button(intent: StartTimerIntent()) {
                    Text("Start the timer")
                        .foregroundStyle(theme.onColor)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                        .frame(maxWidth: .infinity, minHeight: 44)
                }
                .buttonStyle(.borderedProminent)
                .tint(theme.color)
            }
            .font(.subheadline.weight(.semibold))
            .buttonBorderShape(.capsule)
        } else {
            ValidateButton(theme: theme)
        }
    }
}

private struct StopButton: View {
    let timer: TimerGlimpse

    var body: some View {
        Button(intent: StopTimerIntent()) {
            Text(verbatim: timer.content.stopTitle)
                .foregroundStyle(timer.theme.onColor)
                .frame(maxWidth: .infinity, minHeight: 44)
        }
        .buttonStyle(.borderedProminent)
        .buttonBorderShape(.capsule)
        .tint(timer.theme.color)
        .font(.subheadline.weight(.semibold))
    }
}

// Time left, never counting from a date already past. As wide as its longest time can be: aligned where it is shown,
// to the left under its title, to the right in the island closed.
private struct Countdown: View {
    let end: Date

    var body: some View {
        Text(timerInterval: min(Date.now, end)...end, countsDown: true)
            .monospacedDigit()
            .lineLimit(1)
    }
}

private struct RestProgress: View {
    let rest: SessionGlimpse.Rest

    var body: some View {
        ProgressView(timerInterval: min(rest.end - Double(rest.totalS), rest.end)...rest.end, countsDown: true) {
            EmptyView()
        } currentValueLabel: {
            EmptyView()
        }
        .tint(Color(.rest))
        .accessibilityHidden(true)
    }
}

private struct RestButtons: View {
    var body: some View {
        HStack(spacing: 10) {
            Button(intent: ShortenRestIntent()) {
                Text(verbatim: "−15 s")
                    .frame(maxWidth: .infinity, minHeight: 44)
            }
            .accessibilityLabel(Text("Remove 15 seconds"))
            .buttonStyle(.bordered)
            .tint(.white)
            Button(intent: SkipRestIntent()) {
                Text("Skip")
                    .foregroundStyle(Color(.onRest))
                    .frame(maxWidth: .infinity, minHeight: 44)
            }
            .buttonStyle(.borderedProminent)
            .tint(Color(.rest))
            Button(intent: LengthenRestIntent()) {
                Text(verbatim: "+15 s")
                    .frame(maxWidth: .infinity, minHeight: 44)
            }
            .accessibilityLabel(Text("Add 15 seconds"))
            .buttonStyle(.bordered)
            .tint(.white)
        }
        .font(.subheadline.weight(.semibold))
        .buttonBorderShape(.capsule)
    }
}

// The set to do, done with the values shown; the rest follows.
private struct ValidateButton: View {
    let theme: ThemeColor

    var body: some View {
        Button(intent: ValidateSetIntent()) {
            Text("Validate the set")
                .foregroundStyle(theme.onColor)
                .frame(maxWidth: .infinity, minHeight: 44)
        }
        .buttonStyle(.borderedProminent)
        .buttonBorderShape(.capsule)
        .tint(theme.color)
        .font(.subheadline.weight(.semibold))
    }
}

// The H of Halko's icon.
struct HalkoMark: View {
    let theme: ThemeColor

    var body: some View {
        HalkoMarkShape()
            .fill(theme.color)
            .accessibilityElement()
            .accessibilityLabel(Text(verbatim: "Halko"))
    }
}

nonisolated private struct HalkoMarkShape: Shape {
    // The bars of the icon, in its box of 120 (drawn from 20 to 100).
    private static let bars: [(CGRect, CGFloat)] = [
        (CGRect(x: 27, y: 24, width: 22, height: 72), 9),
        (CGRect(x: 71, y: 24, width: 22, height: 72), 9),
        (CGRect(x: 45, y: 51, width: 30, height: 18), 0),
    ]

    func path(in rect: CGRect) -> Path {
        let scale = min(rect.width, rect.height) / 80
        let origin = CGPoint(x: rect.midX - 40 * scale, y: rect.midY - 40 * scale)
        var path = Path()
        for (bar, radius) in Self.bars {
            let frame = CGRect(
                x: origin.x + (bar.minX - 20) * scale,
                y: origin.y + (bar.minY - 20) * scale,
                width: bar.width * scale,
                height: bar.height * scale
            )
            path.addRoundedRect(in: frame, cornerSize: CGSize(width: radius * scale, height: radius * scale))
        }
        return path
    }
}
