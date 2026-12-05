import JSONCore
import Testing

private func sample(bytes: Int) -> String {
    var items: [String] = []
    var size = 0, n = 0
    while size < bytes {
        let item = #"{"id":\#(n),"name":"item \#(n)","tags":["a","b"],"price":12.50,"ok":true}"#
        items.append(item)
        size += item.utf8.count + 1
        n += 1
    }
    return "[" + items.joined(separator: ",") + "]"
}

@Suite struct PerformanceTests {
    @Test func oneMegabyteParseFormatTokenize() throws {
        #if !DEBUG
        let text = sample(bytes: 1_048_576)
        let clock = ContinuousClock()
        let elapsed = try clock.measure {
            let formatted = JSONFormatter.format(try JSONParser.parse(text), indent: 2)
            #expect(!JSONTokenizer.tokens(in: formatted).isEmpty)
        }
        print("1MB parse+format+tokens: \(elapsed)")
        #expect(elapsed < .milliseconds(150))
        #endif
    }
}
