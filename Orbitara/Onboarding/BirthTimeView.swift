import SwiftUI

/// The birth time (Android: ui/onboarding/BirthTimeScreen.kt): the astronomical time instrument,
/// with the native time wheel one tap away as the standard picker. Not knowing it is a real
/// answer, and an untouched clock saves nothing: a time is kept only once an hour is chosen.
struct BirthTimeView: View {
    @Binding var profile: UserProfile
    let onNext: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var hour: Int
    @State private var minute: Int
    @State private var isAm: Bool
    @State private var known: Bool
    @State private var hourChosen: Bool

    init(profile: Binding<UserProfile>, onNext: @escaping () -> Void) {
        _profile = profile
        self.onNext = onNext
        let saved = profile.wrappedValue.birthTime
        let parts = saved.split(separator: ":").compactMap { Int($0) }
        let h24 = parts.count == 2 ? parts[0] : 12
        _hourChosen = State(initialValue: parts.count == 2)
        _hour = State(initialValue: h24 % 12 == 0 ? 12 : h24 % 12)
        _minute = State(initialValue: parts.count == 2 ? parts[1] : 0)
        _isAm = State(initialValue: h24 < 12)
        // A draft that went past this step with no time stored was "I don't know".
        _known = State(initialValue: !(saved.isEmpty && !profile.wrappedValue.birthPlace.isEmpty))
    }

    var body: some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(spacing: 0) {
                    Eyebrow("Time of arrival")
                        .padding(.top, 62)
                    Text("When did you take your first breath?")
                        .textStyle(OrbitaraTextStyle(face: .serif, weight: .regular, size: 40, lineHeight: 45, tracking: -0.4))
                        .foregroundStyle(.ink)
                        .multilineTextAlignment(.center)
                        .padding(.top, 10)
                    Text("Your birth time sets your Rising sign and the twelve houses of your sky.")
                        .textStyle(.todayBody.size(15, lineHeight: 22))
                        .foregroundStyle(.inkSecondary)
                        .multilineTextAlignment(.center)
                        .padding(.top, 6)

                    if known {
                        AstronomicalTimeInstrument(hour: $hour, minute: $minute, isAm: $isAm, hourChosen: $hourChosen)
                            .padding(.top, 14)
                            .transition(reduceMotion ? .identity : .opacity.combined(with: .scale(scale: 0.96, anchor: .top)))
                    }

                    Button {
                        withAnimation(OrbitaraMotion.animation(.standard, reduced: reduceMotion)) { known.toggle() }
                    } label: {
                        HStack(alignment: .top, spacing: 12) {
                            Image(systemName: known ? "circle" : "checkmark.circle")
                                .font(.system(size: 20, weight: .light))
                                .foregroundStyle(known ? Color.inkMuted : Color.gold)
                            VStack(alignment: .leading, spacing: 3) {
                                Text("I don't know my exact birth time")
                                    .textStyle(.todayBody.size(15).weight(known ? .regular : .semibold))
                                    .foregroundStyle(known ? Color.inkSecondary : Color.ink)
                                if !known {
                                    Text("No problem. You can add it later to see your Rising sign and houses.")
                                        .textStyle(.bodySmall.size(13, lineHeight: 16))
                                        .foregroundStyle(Color.gold.opacity(0.85))
                                }
                            }
                            Spacer(minLength: 0)
                        }
                        .padding(.vertical, 12)
                        .frame(minHeight: 56)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.orbitaraPress)
                    .padding(.top, 16)
                    .padding(.bottom, 24)
                }
                .padding(.horizontal, 24)
            }
            .scrollIndicators(.hidden)

            ContinueButton(title: known && !hourChosen ? "Continue without a time" : "Continue") {
                profile.birthTime = known && hourChosen ? Self.format(hour: hour, minute: minute, isAm: isAm) : ""
                onNext()
            }
            .padding(.horizontal, 24)
            .padding(.bottom, 18)
        }
    }

    /// 24-hour "HH:mm", as Android stores it.
    private static func format(hour: Int, minute: Int, isAm: Bool) -> String {
        let h24 = (hour % 12) + (isAm ? 0 : 12)
        return String(format: "%02d:%02d", h24, minute)
    }
}

/// The astronomical time instrument (Android: cinematic/AstronomicalTimeInstrument.kt): an hour
/// orbit and a minute orbit, a hand that takes the short way round, and a Sun or Moon riding it by
/// time of day. Drag or tap the dial; every hour and every five minutes clicks.
struct AstronomicalTimeInstrument: View {
    @Binding var hour: Int
    @Binding var minute: Int
    @Binding var isAm: Bool
    /// False until an hour is picked: no time is shown that was not chosen.
    @Binding var hourChosen: Bool

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var adjustingMinutes = false
    @State private var standardPicker = false
    @State private var markerAngle: Double = -90
    @State private var tick = 0

    private var dark: Bool { colorScheme == .dark }
    private var isDaytime: Bool {
        let h24 = hour == 12 ? (isAm ? 0 : 12) : (isAm ? hour : hour + 12)
        return (6 ... 17).contains(h24)
    }
    private var targetAngle: Double {
        adjustingMinutes ? Double(minute) * 6 - 90 : (Double(hour % 12) + Double(minute) / 60) * 30 - 90
    }

    var body: some View {
        VStack(spacing: 20) {
            readout
            if standardPicker {
                DatePicker("Birth time", selection: wheelTime, displayedComponents: .hourAndMinute)
                    .datePickerStyle(.wheel)
                    .labelsHidden()
                    .frame(maxWidth: 360)
            } else {
                dial
            }
            Button(standardPicker ? "Use the dial" : "Set it with the wheel") {
                tick += 1
                withAnimation(OrbitaraMotion.animation(.standard, reduced: reduceMotion)) { standardPicker.toggle() }
            }
            .textStyle(.bodySmall)
            .foregroundStyle(Color.gold.opacity(0.9))
            .frame(minHeight: 44)
        }
        .sensoryFeedback(.selection, trigger: tick)
        .onAppear { markerAngle = targetAngle }
        .onChange(of: targetAngle) { _, target in
            // Unwrapped so the hand always takes the short way round (11 → 12 → 1).
            let delta = ((target - markerAngle).truncatingRemainder(dividingBy: 360) + 540).truncatingRemainder(dividingBy: 360) - 180
            withAnimation(reduceMotion ? nil : .spring(response: 0.45, dampingFraction: 1)) { markerAngle += delta }
        }
    }

    private var readout: some View {
        HStack(spacing: 4) {
            digits(hourChosen ? String(format: "%02d", hour) : "--", name: "Hour", selected: !adjustingMinutes) { adjustingMinutes = false }
            Text(":").font(OrbitaraFont.custom(.serif, .medium, size: 44)).foregroundStyle(.inkSecondary)
            digits(hourChosen ? String(format: "%02d", minute) : "--", name: "Minute", selected: adjustingMinutes) { adjustingMinutes = true }
            VStack(spacing: 0) {
                period("AM", on: isAm) { isAm = true }
                period("PM", on: !isAm) { isAm = false }
            }
            .padding(.leading, 12)
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(hourChosen ? "Selected time: \(hour) hours, \(minute) minutes \(isAm ? "AM" : "PM")" : "No time chosen yet")
    }

    private func digits(_ text: String, name: String, selected: Bool, action: @escaping () -> Void) -> some View {
        Button {
            tick += 1
            action()
        } label: {
            // Ink and a gold rule when the dial is setting it, quiet otherwise.
            VStack(spacing: 4) {
                Text(text)
                    .font(OrbitaraFont.custom(.serif, .medium, size: 44).monospacedDigit())
                    .foregroundStyle(selected ? Color.ink : Color.inkSecondary)
                Rectangle().fill(selected ? Color.gold : .clear).frame(width: 36, height: 1.6)
            }
            .padding(.horizontal, 6)
            .padding(.vertical, 4)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(name) \(text)")
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private func period(_ text: String, on: Bool, action: @escaping () -> Void) -> some View {
        Button {
            guard !on else { return }
            tick += 1
            action()
        } label: {
            Text(text)
                .font(OrbitaraFont.sans(16, on ? .semibold : .regular))
                .foregroundStyle(on ? Color.gold : Color.inkSecondary)
                .frame(width: 52, height: 48)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(on ? .isSelected : [])
    }

    private var dial: some View {
        let size: CGFloat = 260
        return Canvas { ctx, canvas in
            let c = CGPoint(x: canvas.width / 2, y: canvas.height / 2)
            let rOuter = c.x - 18, rInner = c.x - 46
            func ring(_ r: CGFloat) -> Path { Path(ellipseIn: CGRect(x: c.x - r, y: c.y - r, width: r * 2, height: r * 2)) }
            ctx.stroke(ring(rOuter), with: .color(dark ? Color.gold.opacity(0.12) : Color.lineSeparator.opacity(0.4)), lineWidth: 0.8)
            ctx.stroke(ring(rInner), with: .color(dark ? Color.gold.opacity(0.18) : Color.lineSeparator.opacity(0.6)), lineWidth: 1)
            for i in 0 ..< 60 {
                let a = Double(i * 6 - 90) * .pi / 180
                let major = i % 5 == 0
                let len: CGFloat = major ? 7 : 3.5
                var p = Path()
                p.move(to: CGPoint(x: c.x + (rOuter - len) * cos(a), y: c.y + (rOuter - len) * sin(a)))
                p.addLine(to: CGPoint(x: c.x + rOuter * cos(a), y: c.y + rOuter * sin(a)))
                let color: Color = major && adjustingMinutes ? Color.gold.opacity(0.85)
                    : major ? Color.ink.opacity(0.4)
                    : adjustingMinutes ? Color.gold.opacity(0.3) : Color.lineSeparator.opacity(0.35)
                ctx.stroke(p, with: .color(color), style: StrokeStyle(lineWidth: major ? 1.5 : 0.8, lineCap: .round))
            }
            for h in 1 ... 12 {
                let a = Double(h * 30 - 90) * .pi / 180
                let p = CGPoint(x: c.x + rInner * cos(a), y: c.y + rInner * sin(a))
                let selected = hourChosen && hour == h
                let color: Color = selected ? .gold : !adjustingMinutes ? Color.gold.opacity(0.5) : Color.ink.opacity(0.25)
                let r: CGFloat = selected ? 3.5 : 2
                ctx.fill(Path(ellipseIn: CGRect(x: p.x - r, y: p.y - r, width: r * 2, height: r * 2)), with: .color(color))
            }
            let handR = adjustingMinutes ? rOuter - 6 : rInner
            let rad = markerAngle * .pi / 180
            let tip = CGPoint(x: c.x + handR * cos(rad), y: c.y + handR * sin(rad))
            var hand = Path()
            hand.move(to: c)
            hand.addLine(to: tip)
            // The other hand, quiet. Before a time is chosen both rest faintly at ten past ten, as a
            // watch is shown, so the dial is a clock and claims no time.
            func rest(_ degrees: Double, _ radius: CGFloat, _ width: CGFloat, _ strength: Double) {
                let r = (degrees - 90) * .pi / 180
                var p = Path()
                p.move(to: c)
                p.addLine(to: CGPoint(x: c.x + radius * cos(r), y: c.y + radius * sin(r)))
                ctx.stroke(p, with: .color(Color.gold.opacity(strength)), style: StrokeStyle(lineWidth: width, lineCap: .round))
            }
            if !hourChosen {
                rest(305, rInner * 0.72, 2.4, 0.45)
                rest(60, rOuter - 10, 1.8, 0.45)
            } else if adjustingMinutes {
                rest((Double(hour % 12) + Double(minute) / 60) * 30, rInner * 0.72, 2.4, 0.4)
            } else {
                rest(Double(minute) * 6, rOuter - 10, 1.8, 0.4)
            }
            if hourChosen {
                ctx.stroke(hand, with: .color(Color.gold.opacity(0.75)), style: StrokeStyle(lineWidth: adjustingMinutes ? 1.8 : 2.4, lineCap: .round))
            }
            func dot(_ p: CGPoint, _ r: CGFloat, _ color: Color) {
                ctx.fill(Path(ellipseIn: CGRect(x: p.x - r, y: p.y - r, width: r * 2, height: r * 2)), with: .color(color))
            }
            if !hourChosen {
                // Nothing to point at yet.
            } else if isDaytime {
                dot(tip, 5, .gold)
                dot(tip, 2, .white)
            } else {
                dot(tip, 4.5, Color(red: 0.96, green: 0.94, blue: 0.9))
                dot(CGPoint(x: tip.x - 2.5, y: tip.y - 1), 4.2, dark ? Color(red: 0.07, green: 0.08, blue: 0.13) : .cardElevated)
            }
            dot(c, 8, .gold)
            dot(c, 3, dark ? Color(red: 0.06, green: 0.07, blue: 0.11) : .white)
        }
        .frame(width: size, height: size)
        .background(Color.cardElevated, in: Circle())
        .overlay(Circle().strokeBorder(Color.gold.opacity(0.45), lineWidth: 1.2))
        .contentShape(Circle())
        .gesture(DragGesture(minimumDistance: 0).onChanged { value in
            let dx = value.location.x - size / 2, dy = value.location.y - size / 2
            var deg = atan2(dy, dx) * 180 / .pi + 90
            if deg < 0 { deg += 360 }
            if adjustingMinutes {
                let m = Int((deg / 6).rounded()) % 60
                if m != minute {
                    if m / 5 != minute / 5 { tick += 1 }
                    minute = m
                }
            } else {
                let raw = Int((deg / 30).rounded()) % 12
                let h = raw == 0 ? 12 : raw
                if h != hour || !hourChosen {
                    tick += 1
                    hour = h
                    hourChosen = true
                }
            }
        })
        .accessibilityElement()
        .accessibilityLabel(adjustingMinutes ? "Minute dial: \(minute) minutes" : hourChosen ? "Hour dial: \(hour) o'clock" : "Hour dial, nothing chosen")
        .accessibilityAdjustableAction { direction in
            let step = direction == .increment ? 1 : -1
            if adjustingMinutes { minute = (minute + step + 60) % 60 } else {
                hour = (hour - 1 + step + 12) % 12 + 1
                hourChosen = true
            }
        }
    }

    /// The native wheel, bound to the same hour, minute and half of the day.
    private var wheelTime: Binding<Date> {
        Binding {
            let h24 = (hour % 12) + (isAm ? 0 : 12)
            return Calendar.current.date(from: DateComponents(year: 2000, month: 1, day: 1, hour: h24, minute: minute)) ?? .now
        } set: { date in
            let c = Calendar.current.dateComponents([.hour, .minute], from: date)
            let h24 = c.hour ?? 12
            hour = h24 % 12 == 0 ? 12 : h24 % 12
            minute = c.minute ?? 0
            isAm = h24 < 12
            hourChosen = true
        }
    }
}
