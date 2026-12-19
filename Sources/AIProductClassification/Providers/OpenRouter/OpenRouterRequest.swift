import Foundation

#if canImport(FoundationNetworking)
  import FoundationNetworking
#endif

extension OpenRouterConfiguration {
  func makeRequest(_ input: AIRequest) throws -> URLRequest {
    guard let schema = try? JSONSerialization.jsonObject(with: input.schema) as? [String: Any]
    else {
      throw ClassificationError.invalidConfiguration
    }
    var parts: [[String: Any]] = [["type": "text", "text": input.text]]
    if let image = input.image {
      parts.append(["type": "image_url", "image_url": ["url": try imageString(image)]])
    }
    let messages: [[String: Any]] = [
      ["role": "system", "content": input.systemPrompt],
      ["role": "user", "content": parts],
    ]
    var payload: [String: Any] = [
      "model": model, "max_tokens": maxOutputTokens, "messages": messages,
      "provider": ["require_parameters": true],
      "response_format": [
        "type": "json_schema",
        "json_schema": ["name": input.schemaName, "strict": true, "schema": schema]
          as [String: Any],
      ] as [String: Any],
    ]
    payload["temperature"] = temperature
    var request = URLRequest(
      url: endpoint, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: timeout)
    request.httpMethod = "POST"
    request.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")
    request.setValue("application/json", forHTTPHeaderField: "Content-Type")
    request.httpBody = try JSONSerialization.data(withJSONObject: payload)
    return request
  }

  private func imageString(_ image: ProductImage) throws -> String {
    switch image {
    case .url(let url):
      guard ["https", "http"].contains(url.scheme?.lowercased() ?? ""),
        !(url.host ?? "").isEmpty, url.user == nil, url.password == nil
      else {
        throw ClassificationError.invalidImage
      }
      return url.absoluteString
    case .data(let data, let mime):
      let type = mime.lowercased()
      guard !data.isEmpty, data.count <= maxImageBytes,
        ["image/jpeg", "image/png", "image/webp", "image/gif"].contains(type)
      else {
        throw ClassificationError.invalidImage
      }
      return "data:\(type);base64,\(data.base64EncodedString())"
    }
  }
}
