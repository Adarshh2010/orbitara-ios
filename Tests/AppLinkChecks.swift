import Foundation

@main
enum AppLinkChecks {
    static func main() {
        func parse(_ raw: String) -> AppLink? { URL(string: raw).flatMap(AppLink.parse) }
        precondition(parse("orbitara://today") == .home)
        precondition(parse("orbitara://moon") == .moon)
        precondition(parse("orbitara://sky") == .sky)
        precondition(parse("orbitara://celestial") == .skyEvents)
        precondition(parse("orbitara://sky?event=full_2026-10-26") == .skyEvent("full_2026-10-26"))
        precondition(parse("orbitara://read?id=planet_jupiter") == .read("planet_jupiter"))
        precondition(parse("orbitara://natal?bigthree=Moon") == .bigThree("moon"))
        precondition(parse("orbitara://natal/pdf") == .chartStudio)
        precondition(parse("orbitara://compatibility/report") == .compatibility)
        precondition(parse("orbitara://moon#section") == nil)
        precondition(parse("orbitara://read?id=x&id=y") == nil)
        precondition(parse("orbitara://ask?question=Work%20+%20home") == .ask("Work + home"))
        precondition(parse("orbitara://sky-event?id=full_2026-10-26") == .skyEvent("full_2026-10-26"))
        for raw in ["orbitara://sky-event", "orbitara://sky-event?id=", "orbitara://sky-event?id=x%2Fy", "orbitara://sky-event?id=x&id=y", "orbitara://sky-event?id=x&send=true", "orbitara://sky-event?id=" + String(repeating: "a", count: 81)] { precondition(parse(raw) == nil) }
        precondition(parse("orbitara://journal") == .journal)
        precondition(parse("orbitara://orba") == .orba)
        precondition(parse("orbitara://sound") == .sound)
        precondition(parse("orbitara://invite?ref=ABCD1234") == .invite("ABCD1234"))
        precondition(parse("orbitara://invite") == .invite(nil))
        precondition(parse("orbitara://invite?ref=" + String(repeating: "A", count: 13)) == nil)
        precondition(parse("orbitara://tarot") == .tarot)
        precondition(parse("orbitara://palmistry") == .palm)
        precondition(parse("orbitara://match") == .compatibility)
        precondition(parse("orbitara://forecast2027") == .year2027)
        precondition(parse("orbitara://natal") == .birthChart)
        precondition(parse("orbitara://numerology") == .numerology)
        precondition(parse("orbitara://ask?question=Hello%20there") == .ask("Hello there"))
        precondition(parse("orbitara://ask?question=%20%20") == .ask(nil))
        precondition(parse("orbitara://ask?question=" + String(repeating: "a", count: 6001)) == .ask(String(repeating: "a", count: 6000)))
        precondition(parse("https://myorbitara.app/ask") == nil)
        precondition(parse("orbitara://user@ask?question=hello") == nil)
        precondition(parse("orbitara://ask:9999") == nil)
        precondition(parse("orbitara://delete-account") == nil)
        precondition(parse("orbitara://profile/delete") == nil)
        print("App link checks passed: routes, decoded drafts, limits and rejected URLs.")
    }
}
