import Foundation

enum AppEnvironment: String, CaseIterable {
    case development = "development"
    case staging = "staging"
    case production = "production"
    
    static var current: AppEnvironment {
        #if DEBUG
        return .development
        #else
        // In production, you might want to read this from a configuration file
        // or environment variable
        return .production
        #endif
    }
    
    var capitalized: String {
        return rawValue.capitalized
    }
}

struct AppConfig {
    static let shared = AppConfig()
    
    static var useStreamingHTML: Bool = false // Toggle this to control streaming vs non-streaming
    
    private let configDict: [String: Any]?
    private let _clientID: String
    
    private init() {
        // Try to load configuration from plist file
        if let path = Bundle.main.path(forResource: "Config", ofType: "plist"),
           let dict = NSDictionary(contentsOfFile: path) as? [String: Any] {
            self.configDict = dict
        } else {
            self.configDict = nil
            print("Warning: Config.plist not found, using default configuration")
        }
        
        // Initialize persistent client ID
        self._clientID = Self.getOrCreateClientID()
    }
    
    /// Returns the persistent client ID for this app installation
    var clientID: String {
        return _clientID
    }
    
    /// Gets or creates a persistent client ID stored in Keychain
    private static func getOrCreateClientID() -> String {
        let service = Bundle.main.bundleIdentifier ?? "com.slate.app"
        let account = "client-id"
        
        // First check if we have an ID in Keychain
        if let existingID = getKeychainValue(service: service, account: account) {
            return existingID
        }
        
        // Check for migration from UserDefaults (for existing users)
        let userDefaultsKey = "AppClientID"
        if let existingID = UserDefaults.standard.string(forKey: userDefaultsKey) {
            // Migrate to Keychain
            setKeychainValue(existingID, service: service, account: account)
            UserDefaults.standard.removeObject(forKey: userDefaultsKey)
            print("Migrated client ID to Keychain: \(existingID)")
            return existingID
        }
        
        // Generate a new UUID-based client ID
        let newClientID = UUID().uuidString
        setKeychainValue(newClientID, service: service, account: account)
        
        print("Generated new client ID: \(newClientID)")
        return newClientID
    }
    
    /// Retrieves a value from the Keychain
    private static func getKeychainValue(service: String, account: String) -> String? {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne
        ]
        
        var result: AnyObject?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        
        guard status == errSecSuccess,
              let data = result as? Data,
              let value = String(data: data, encoding: .utf8) else {
            return nil
        }
        
        return value
    }
    
    /// Stores a value in the Keychain
    private static func setKeychainValue(_ value: String, service: String, account: String) {
        guard let data = value.data(using: .utf8) else { return }
        
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecValueData as String: data
        ]
        
        // Try to update first
        let updateQuery: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account
        ]
        
        let updateAttributes: [String: Any] = [
            kSecValueData as String: data
        ]
        
        let updateStatus = SecItemUpdate(updateQuery as CFDictionary, updateAttributes as CFDictionary)
        
        if updateStatus == errSecItemNotFound {
            // Item doesn't exist, add it
            SecItemAdd(query as CFDictionary, nil)
        }
    }
    
    private func getValue<T>(for key: String, defaultValue: T, section: String = "AI") -> T {
        guard let configDict = configDict,
              let sectionConfig = configDict[section] as? [String: Any] else {
            return defaultValue
        }
        
        // Navigate through the nested dictionary structure
        let keys = key.components(separatedBy: ".")
        var current: Any = sectionConfig
        
        for k in keys {
            if let dict = current as? [String: Any], let value = dict[k] {
                current = value
            } else {
                return defaultValue
            }
        }
        
        if let typedValue = current as? T {
            return typedValue
        }
        
        return defaultValue
    }
    
    /// GitHub repository for update checks (configurable)
    private var githubRepo: String {
        // Allow configuration via plist, fallback to default
        return getValue(for: "GitHubRepo", defaultValue: "Slate-AI/slate-app", section: "Updates")
    }

    var updateCheckURL: String {
        return "https://api.github.com/repos/\(githubRepo)/releases/latest"
    }
    
    var requestTimeout: TimeInterval {
        let key = "Timeouts.RequestTimeout.\(AppEnvironment.current.capitalized)"
        return getValue(for: key, defaultValue: defaultRequestTimeout)
    }
    
    var resourceTimeout: TimeInterval {
        let key = "Timeouts.ResourceTimeout.\(AppEnvironment.current.capitalized)"
        return getValue(for: key, defaultValue: defaultResourceTimeout)
    }
    
    // MARK: - First Launch Tracking

    var isFirstLaunch: Bool {
        return !UserDefaults.standard.bool(forKey: "HasLaunchedBefore")
    }

    /// Marks the app as having launched before (call this after showing welcome screen)
    func markAsLaunched() {
        UserDefaults.standard.set(true, forKey: "HasLaunchedBefore")
    }
    
    // MARK: - Default Values (fallback when plist is not available)
    private var defaultRequestTimeout: TimeInterval {
        switch AppEnvironment.current {
        case .development:
            return 60.0
        case .staging, .production:
            return 30.0
        }
    }

    private var defaultResourceTimeout: TimeInterval {
        switch AppEnvironment.current {
        case .development:
            return 300.0
        case .staging, .production:
            return 120.0
        }
    }
    
} 
