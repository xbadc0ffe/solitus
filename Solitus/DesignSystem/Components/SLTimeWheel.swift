import SwiftUI
import UIKit

/// A time-of-day wheel whose touch area is exactly what it draws.
///
/// SwiftUI's wheel-style `DatePicker` keeps the system picker at its own
/// height (216 points) whatever frame it is given. `.clipped()` hides the
/// overflow but the hidden part still takes touches, so a control drawn
/// just above or below the wheel was caught by it: taps aimed at the
/// preferred-time chips turned the wheel instead. Here the system picker is
/// sized to, and held inside, a view of exactly the drawn size. UIKit never
/// offers a touch to a subview outside its parent's bounds, so nothing
/// outside the drawn wheel can reach it.
///
/// `minutes` is the time as minutes after midnight, 0 to 1439.
struct SLTimeWheel: UIViewRepresentable {
    @Binding var minutes: Int
    /// The calendar and time zone the minutes are read in.
    var calendar: Calendar
    var height: CGFloat = SLTimeWheel.defaultHeight

    static let defaultHeight: CGFloat = 150

    func makeCoordinator() -> Coordinator {
        Coordinator(minutes: $minutes, calendar: calendar)
    }

    func makeUIView(context: Context) -> SLTimeWheelContainer {
        let container = SLTimeWheelContainer()
        container.picker.addTarget(context.coordinator, action: #selector(Coordinator.changed(_:)), for: .valueChanged)
        return container
    }

    func updateUIView(_ container: SLTimeWheelContainer, context: Context) {
        context.coordinator.minutes = $minutes
        context.coordinator.calendar = calendar
        let picker = container.picker
        picker.locale = context.environment.locale
        if picker.calendar != calendar {
            picker.calendar = calendar
            picker.timeZone = calendar.timeZone
        }
        if context.coordinator.minutes(of: picker.date) != minutes, let date = context.coordinator.date(for: minutes) {
            picker.setDate(date, animated: false)
        }
    }

    func sizeThatFits(_ proposal: ProposedViewSize, uiView: SLTimeWheelContainer, context: Context) -> CGSize? {
        CGSize(width: proposal.width ?? 320, height: height)
    }

    final class Coordinator: NSObject {
        var minutes: Binding<Int>
        var calendar: Calendar

        init(minutes: Binding<Int>, calendar: Calendar) {
            self.minutes = minutes
            self.calendar = calendar
        }

        @objc func changed(_ picker: UIDatePicker) {
            let value = minutes(of: picker.date)
            if value != minutes.wrappedValue {
                minutes.wrappedValue = value
            }
        }

        func minutes(of date: Date) -> Int {
            let parts = calendar.dateComponents([.hour, .minute], from: date)
            return (parts.hour ?? 0) * 60 + (parts.minute ?? 0)
        }

        /// The time on a fixed day with no daylight-saving change, so every
        /// time of day exists. Only the time is ever read back.
        func date(for minutes: Int) -> Date? {
            let clamped = min(max(minutes, 0), 24 * 60 - 1)
            return calendar.date(from: DateComponents(year: 2001, month: 1, day: 15, hour: clamped / 60, minute: clamped % 60))
        }
    }
}

/// The view that holds the system picker. It clips to its bounds, and the
/// picker always fills it exactly.
final class SLTimeWheelContainer: UIView {
    let picker = UIDatePicker()

    override init(frame: CGRect) {
        super.init(frame: frame)
        clipsToBounds = true
        backgroundColor = .clear
        picker.datePickerMode = .time
        picker.preferredDatePickerStyle = .wheels
        picker.backgroundColor = .clear
        picker.frame = bounds
        picker.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        addSubview(picker)
    }

    required init?(coder: NSCoder) {
        nil
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        picker.frame = bounds
    }
}
