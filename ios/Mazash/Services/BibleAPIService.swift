import Foundation

/// Open-source Bible API client powered by bible-api.com (github.com/seven1m/bible_api).
/// Used to fetch alternate public-domain translations (WEB, BBE, ASV) on demand.
enum BibleAPIService {
    enum Translation: String, CaseIterable, Identifiable {
        case kjv = "kjv"
        case web = "web"
        case bbe = "bbe"
        case asv = "asv"

        var id: String { rawValue }
        var label: String { rawValue.uppercased() }
        var fullName: String {
            switch self {
            case .kjv: return "King James Version"
            case .web: return "World English Bible"
            case .bbe: return "Bible in Basic English"
            case .asv: return "American Standard Version"
            }
        }
    }

    private struct APIResponse: Decodable {
        let reference: String
        let text: String
        let translation_id: String?
        let translation_name: String?
    }

    static func fetchVerse(reference: String, translation: Translation) async throws -> String {
        let encoded = reference.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? reference
        guard let url = URL(string: "https://bible-api.com/\(encoded)?translation=\(translation.rawValue)") else {
            throw URLError(.badURL)
        }
        let (data, response) = try await URLSession.shared.data(from: url)
        guard let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode) else {
            throw URLError(.badServerResponse)
        }
        let decoded = try JSONDecoder().decode(APIResponse.self, from: data)
        return decoded.text.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
