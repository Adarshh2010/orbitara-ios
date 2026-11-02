import Foundation

@main enum DailyReadingPresentationChecks {
    static func main() throws {
        let path = CommandLine.arguments[1]
        let cases = try JSONDecoder().decode([DailyReadingViewData].self, from: Data(contentsOf: URL(fileURLWithPath: path)))
        precondition(cases.count == 56)
        for item in cases {
            precondition(item.shortReading)
            precondition(Set(item.picks.map(\.label)).count == item.picks.count)
            for pick in item.picks {
                precondition(!pick.value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                if ["Wear", "Carry"].contains(pick.label) {
                    precondition(pick.explanation?.title.isEmpty == false && pick.explanation?.body.isEmpty == false)
                } else { precondition(pick.explanation == nil) }
            }
        }
        precondition(cases.contains { $0.picks.contains { $0.value == "नीला" } })
        precondition(cases.contains { $0.picks.count == 1 && $0.picks.first?.label == "Carry" })
        print("Daily reading presentation checks passed: 56 real shared JSON cases, native decoding, weekday explanations, omitted values and multilingual picks. No account, network, preference or system action was used.")
    }
}
