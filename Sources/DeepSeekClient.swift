import Foundation
import UIKit

/// AI 返回的饮食分析结果
struct MealNutrition: Codable, Equatable {
    var summary: String
    var detail: String
    var kcal: Double
    var protein: Double
    var fat: Double
    var carbs: Double
}

enum DeepSeekError: LocalizedError {
    case noKey
    case badImage
    case http(Int, String)
    case badJSON(String)
    case empty

    var errorDescription: String? {
        switch self {
        case .noKey: return "还没填 API Key，去设置里填"
        case .badImage: return "图片处理失败"
        case .http(let code, let body): return "接口返回 \(code)：\(body.prefix(120))"
        case .badJSON(let s): return "解析失败：\(s.prefix(120))"
        case .empty: return "模型没有返回内容"
        }
    }
}

struct DeepSeekClient {
    let apiKey: String
    /// 高清模式：最长边 1568、JPEG 0.9（更贵，小字与细节更清楚）
    var hd: Bool = false

    static let endpoint = URL(string: "https://api.deepseek.com/chat/completions")!
    static let model = "deepseek-flash"

    private static let prompt = """
    你是营养师。识别图片里的食物，估算分量和营养数据。
    只输出一个 JSON 对象，不要解释、不要 markdown 代码块、不要多余文字。
    字段说明：
    summary：一句话概括（例："一碗牛肉面加一个鸡蛋"）
    detail：逐项列出每样食物和估算克数，用中文分号分隔
    kcal：总热量，千卡，纯数字
    protein：蛋白质克数，纯数字
    fat：脂肪克数，纯数字
    carbs：碳水克数，纯数字
    """

    func analyzeFood(image: UIImage) async throws -> MealNutrition {
        guard !apiKey.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw DeepSeekError.noKey
        }
        guard let base64 = Self.jpegBase64(image, maxSide: hd ? 1568 : 1024, quality: hd ? 0.9 : 0.8) else {
            throw DeepSeekError.badImage
        }

        let body: [String: Any] = [
            "model": Self.model,
            "stream": false,
            "temperature": 0.2,
            "messages": [
                [
                    "role": "user",
                    "content": [
                        ["type": "text", "text": Self.prompt],
                        ["type": "image_url", "image_url": ["url": "data:image/jpeg;base64,\(base64)"]]
                    ]
                ]
            ]
        ]

        var request = URLRequest(url: Self.endpoint)
        request.httpMethod = "POST"
        request.timeoutInterval = 60
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("Bearer \(apiKey.trimmingCharacters(in: .whitespacesAndNewlines))",
                         forHTTPHeaderField: "Authorization")
        request.httpBody = try JSONSerialization.data(withJSONObject: body)

        let (data, response) = try await URLSession.shared.data(for: request)
        let code = (response as? HTTPURLResponse)?.statusCode ?? 0
        guard code == 200 else {
            throw DeepSeekError.http(code, String(data: data, encoding: .utf8) ?? "")
        }

        let root = try JSONSerialization.jsonObject(with: data) as? [String: Any]
        let choices = root?["choices"] as? [[String: Any]]
        let message = choices?.first?["message"] as? [String: Any]
        let content = (message?["content"] as? String) ?? ""
        guard !content.isEmpty else { throw DeepSeekError.empty }

        guard let jsonText = Self.extractJSON(from: content),
              let jsonData = jsonText.data(using: .utf8) else {
            throw DeepSeekError.badJSON(content)
        }

        do {
            return try JSONDecoder().decode(MealNutrition.self, from: jsonData)
        } catch {
            throw DeepSeekError.badJSON(jsonText)
        }
    }

    /// 从模型回复里抠出第一个 {...} 对象
    private static func extractJSON(from text: String) -> String? {
        guard let start = text.firstIndex(of: "{"),
              let end = text.lastIndex(of: "}"),
              start < end else { return nil }
        return String(text[start...end])
    }

    /// 压到最长边 1024 并转 base64 JPEG
    static func jpegBase64(_ image: UIImage, maxSide: CGFloat = 1024, quality: CGFloat = 0.8) -> String? {
        let longest = max(image.size.width, image.size.height)
        guard longest > 0 else { return nil }
        let scale = min(1, maxSide / longest)
        let size = CGSize(width: max(1, image.size.width * scale),
                          height: max(1, image.size.height * scale))
        let renderer = UIGraphicsImageRenderer(size: size)
        let resized = renderer.image { _ in
            image.draw(in: CGRect(origin: .zero, size: size))
        }
        return resized.jpegData(compressionQuality: quality)?.base64EncodedString()
    }
}
