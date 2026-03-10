import Foundation
import Security

class AIKeyManager {
    static let shared = AIKeyManager()

    private init() {}

    private func service(for provider: AIProviderType) -> String {
        return "com.slate.apikey.\(provider.rawValue.lowercased())"
    }

    func getAPIKey(for provider: AIProviderType) -> String? {
        let query: [String: Any] = [
            kSecClass as String:       kSecClassGenericPassword,
            kSecAttrService as String: service(for: provider),
            kSecReturnData as String:  true,
            kSecMatchLimit as String:  kSecMatchLimitOne
        ]
        var item: CFTypeRef?
        guard SecItemCopyMatching(query as CFDictionary, &item) == errSecSuccess,
              let data = item as? Data,
              let key = String(data: data, encoding: .utf8),
              !key.isEmpty else {
            return nil
        }
        return key
    }

    func setAPIKey(_ apiKey: String, for provider: AIProviderType) {
        // Always remove existing entry first
        let deleteQuery: [String: Any] = [
            kSecClass as String:       kSecClassGenericPassword,
            kSecAttrService as String: service(for: provider)
        ]
        SecItemDelete(deleteQuery as CFDictionary)

        guard !apiKey.isEmpty, let data = apiKey.data(using: .utf8) else { return }

        let addQuery: [String: Any] = [
            kSecClass as String:            kSecClassGenericPassword,
            kSecAttrService as String:      service(for: provider),
            kSecValueData as String:        data,
            kSecAttrAccessible as String:   kSecAttrAccessibleAfterFirstUnlock
        ]
        SecItemAdd(addQuery as CFDictionary, nil)
    }

    func deleteAPIKey(for provider: AIProviderType) {
        let query: [String: Any] = [
            kSecClass as String:       kSecClassGenericPassword,
            kSecAttrService as String: service(for: provider)
        ]
        SecItemDelete(query as CFDictionary)
    }
}
