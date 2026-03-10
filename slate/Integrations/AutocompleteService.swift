import Foundation

struct DuckDuckGoSuggestion: Codable {
    let phrase: String
}

final class AutocompleteService {
    static let shared = AutocompleteService()
    private init() {}

    private let decoder = JSONDecoder()

    func fetchDuckDuckGoSuggestions(query: String) async throws -> [String] {
        guard let encoded = query.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed),
              let url = URL(string: "https://duckduckgo.com/ac/?q=\(encoded)") else {
            return []
        }

        let (data, response) = try await URLSession.shared.data(from: url)
        guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
            return []
        }
        if let suggestions = try? decoder.decode([DuckDuckGoSuggestion].self, from: data) {
            return suggestions.map { $0.phrase }
        }
        return []
    }

    func fetchGoogleSuggestions(query: String) async throws -> [String] {
        guard let encoded = query.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed),
              let url = URL(string: "https://suggestqueries.google.com/complete/search?client=firefox&q=\(encoded)") else {
            return []
        }

        let (data, response) = try await URLSession.shared.data(from: url)
        guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
            return []
        }

        // Google (firefox client) returns a JSON array like: ["query", ["suggest1", "suggest2", ...], ...]
        let json = try JSONSerialization.jsonObject(with: data, options: [])
        if let arr = json as? [Any], arr.count >= 2, let suggestions = arr[1] as? [String] {
            return suggestions
        }
        return []
    }

    /// Default suggestions provider. Uses DuckDuckGo. Falls back to Google if DDG returns none.
    func fetchSuggestions(query: String) async -> [String] {
        guard !query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return [] }
        if let ddg = try? await fetchDuckDuckGoSuggestions(query: query), !ddg.isEmpty {
            return ddg
        }
        if let google = try? await fetchGoogleSuggestions(query: query), !google.isEmpty {
            return google
        }
        return []
    }
}


