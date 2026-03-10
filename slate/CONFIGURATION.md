# Configuration Guide

This document explains how to configure the Slate app for different environments.

## Overview

The app uses a multi-layered configuration system:

1. **AppConfig.swift** - Main configuration interface
2. **Config.plist** - Environment-specific settings
3. **Models.swift** - Data model definitions

## Configuration Components

### AppConfig.swift
Located in `slate/Models/AppConfig.swift`, this is the main configuration interface that:
- Provides type-safe access to configuration values
- Handles environment detection (development/staging/production)
- Provides sensible defaults for all settings
- Manages configuration loading and validation

### Config.plist
Located in `slate/Config.plist`, this file contains environment-specific settings that can be modified without recompiling the app.

### Models.swift
Located in `slate/Models/Models.swift`, this file contains all data models:
- SwiftData models for persistence
- API request/response models
- Configuration-related models

## Environment Configuration

The app supports three environments:

### Development
- **Server URL**: `http://localhost:3000`
- **Request Timeout**: 60 seconds
- **Resource Timeout**: 300 seconds
- **Logging**: Verbose

### Staging
- **Server URL**: `https://staging-api.yourdomain.com`
- **Request Timeout**: 30 seconds
- **Resource Timeout**: 120 seconds
- **Logging**: Standard

### Production
- **Server URL**: `https://api.yourdomain.com`
- **Request Timeout**: 30 seconds
- **Resource Timeout**: 120 seconds
- **Logging**: Minimal

## Configuration Steps

### 1. Environment Setup
1. Open `slate/Config.plist`
2. Set the appropriate server URL for your environment
3. Adjust timeouts as needed
4. Set logging level

### 2. API Configuration
1. Open `slate/Models/AppConfig.swift`
2. Verify the configuration loading logic
3. Test with your API endpoints

## Environment Detection

The app automatically detects the environment:
- **Development**: When built in DEBUG mode (`#if DEBUG`)
- **Production**: When built in RELEASE mode

To manually override the environment, you can modify the `AppEnvironment.current` computed property in `AppConfig.swift`.

## Adding New Configuration

To add new configuration options:

1. **Add to Config.plist**:
```xml
<key>NewFeature</key>
<dict>
    <key>Development</key>
    <string>dev-value</string>
    <key>Staging</key>
    <string>staging-value</string>
    <key>Production</key>
    <string>prod-value</string>
</dict>
```

2. **Add to AppConfig.swift**:
```swift
var newFeatureValue: String {
    let key = "NewFeature.\(AppEnvironment.current.rawValue.capitalized)"
    return getValue(for: key, defaultValue: defaultNewFeatureValue)
}

private var defaultNewFeatureValue: String {
    switch AppEnvironment.current {
    case .development:
        return "dev-value"
    case .staging:
        return "staging-value"
    case .production:
        return "prod-value"
    }
}
```

## Best Practices

1. **Never commit sensitive data** (API keys, passwords) to source control
2. **Use environment variables** for truly sensitive configuration
3. **Keep Config.plist in source control** for non-sensitive settings
4. **Document all configuration options** in this file
5. **Test configuration changes** in all environments before deploying

## Security Notes

- The `Config.plist` file is bundled with the app and can be read by users
- Do not store sensitive information (API keys, passwords) in this file
- Use environment variables or secure storage for sensitive data
- Consider using Apple's Keychain for storing sensitive configuration 