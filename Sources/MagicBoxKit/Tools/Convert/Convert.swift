import Foundation
import JSONCore

struct ConvertError: Error, Equatable {
    var line: Int?
    let message: String
}

enum Convert {
    enum Direction: String, CaseIterable, Sendable {
        case jsonToYAML, yamlToJSON, jsonToCSV, csvToJSON

        var title: String {
            switch self {
            case .jsonToYAML: "JSON → YAML"
            case .yamlToJSON: "YAML → JSON"
            case .jsonToCSV: "JSON → CSV"
            case .csvToJSON: "CSV → JSON"
            }
        }

        var reversed: Direction {
            switch self {
            case .jsonToYAML: .yamlToJSON
            case .yamlToJSON: .jsonToYAML
            case .jsonToCSV: .csvToJSON
            case .csvToJSON: .jsonToCSV
            }
        }
    }

    static func run(_ direction: Direction, _ input: String, inferTypes: Bool = false) throws -> String {
        switch direction {
        case .jsonToYAML: try YAMLConvert.yaml(from: parse(input))
        case .yamlToJSON: try pretty(YAMLConvert.json(from: input))
        case .jsonToCSV: try CSVConvert.csv(from: parse(input))
        case .csvToJSON: try pretty(CSVConvert.json(from: input, inferTypes: inferTypes))
        }
    }

    private static func parse(_ json: String) throws -> JSONNode {
        do {
            return try JSONParser.parse(json)
        } catch {
            throw ConvertError(line: error.line, message: error.message)
        }
    }

    private static func pretty(_ json: String) throws -> String {
        JSONFormatter.format(try parse(json), indent: 2)
    }

    static func quote(_ string: String) -> String {
        let data = try? JSONSerialization.data(withJSONObject: string, options: [.fragmentsAllowed, .withoutEscapingSlashes])
        return data.map { String(decoding: $0, as: UTF8.self) } ?? "\"\""
    }

    static func isJSONNumber(_ text: String) -> Bool {
        text.range(of: #"^-?(0|[1-9]\d*)(\.\d+)?([eE][+-]?\d+)?$"#, options: .regularExpression) != nil
    }
}
