//
//  SiteSecurityInfo.swift
//  slate
//
//  Created by AI Assistant on 12/30/24.
//

import Foundation
import Security

// MARK: - Site Security Information Model
struct SiteSecurityInfo {
    let isSecure: Bool
    let connectionType: ConnectionType
    let certificateInfo: CertificateInfo?
    let url: URL?
    
    enum ConnectionType {
        case secure
        case insecure
        case unknown
        
        var displayName: String {
            switch self {
            case .secure:
                return "Secure"
            case .insecure:
                return "Not Secure"
            case .unknown:
                return "Unknown"
            }
        }
        
        var iconName: String {
            switch self {
            case .secure:
                return "lock.fill"
            case .insecure:
                return "exclamationmark.triangle.fill"
            case .unknown:
                return "questionmark.circle.fill"
            }
        }
        
        var color: String {
            switch self {
            case .secure:
                return "green"
            case .insecure:
                return "red"
            case .unknown:
                return "orange"
            }
        }
    }
}

// MARK: - Certificate Information Model
struct CertificateInfo {
    let commonName: String?
    let organization: String?
    let organizationalUnit: String?
    let issuer: String?
    let validFrom: Date?
    let validTo: Date?
    let serialNumber: String?
    let signatureAlgorithm: String?
    let keySize: String?
    let fingerprint: String?
    
    var isValid: Bool {
        guard let validFrom = validFrom, let validTo = validTo else { return false }
        let now = Date()
        return now >= validFrom && now <= validTo
    }
    
    var daysUntilExpiry: Int? {
        guard let validTo = validTo else { return nil }
        let calendar = Calendar.current
        return calendar.dateComponents([.day], from: Date(), to: validTo).day
    }
}

// MARK: - Site Security Manager
class SiteSecurityManager: ObservableObject {
    @Published var currentSiteInfo: SiteSecurityInfo?
    
    static let shared = SiteSecurityManager()
    
    private init() {}
    
    func updateSiteInfo(for url: URL?, serverTrust: SecTrust? = nil) {
        guard let url = url else {
            currentSiteInfo = SiteSecurityInfo(
                isSecure: false,
                connectionType: .unknown,
                certificateInfo: nil,
                url: nil
            )
            return
        }
        
        let isHTTPS = url.scheme?.lowercased() == "https"
        let connectionType: SiteSecurityInfo.ConnectionType = isHTTPS ? .secure : .insecure
        
        var certificateInfo: CertificateInfo?
        if let serverTrust = serverTrust, isHTTPS {
            certificateInfo = extractCertificateInfo(from: serverTrust)
        }
        
        currentSiteInfo = SiteSecurityInfo(
            isSecure: isHTTPS,
            connectionType: connectionType,
            certificateInfo: certificateInfo,
            url: url
        )
    }
    
    private func extractCertificateInfo(from serverTrust: SecTrust) -> CertificateInfo? {
        // Use the modern API but fall back to deprecated if needed
        let certificate: SecCertificate?
        if #available(macOS 12.0, *) {
            guard let certificateChain = SecTrustCopyCertificateChain(serverTrust),
                  CFArrayGetCount(certificateChain) > 0 else {
                return nil
            }
            certificate = unsafeBitCast(CFArrayGetValueAtIndex(certificateChain, 0), to: SecCertificate.self)
        } else {
            // Fallback to deprecated API for older macOS versions
            guard SecTrustGetCertificateCount(serverTrust) > 0 else {
                return nil
            }
            certificate = SecTrustGetCertificateAtIndex(serverTrust, 0)
        }
        
        guard let cert = certificate else { return nil }
        
        let commonName = getCertificateValue(certificate: cert, key: kSecOIDCommonName)
        let organization = getCertificateValue(certificate: cert, key: kSecOIDOrganizationName)
        let organizationalUnit = getCertificateValue(certificate: cert, key: kSecOIDOrganizationalUnitName)
        
        // Get issuer information
        let issuer = getCertificateIssuer(certificate: cert)
        
        // Get validity dates
        let (validFrom, validTo) = getCertificateValidityDates(certificate: cert)
        
        // Get serial number
        let serialNumber = getCertificateSerialNumber(certificate: cert)
        
        // Get signature algorithm
        let signatureAlgorithm = getCertificateSignatureAlgorithm(certificate: cert)
        
        // Get public key info
        let keySize = getCertificateKeySize(certificate: cert)
        
        // Get fingerprint
        let fingerprint = getCertificateFingerprint(certificate: cert)
        
        return CertificateInfo(
            commonName: commonName,
            organization: organization,
            organizationalUnit: organizationalUnit,
            issuer: issuer,
            validFrom: validFrom,
            validTo: validTo,
            serialNumber: serialNumber,
            signatureAlgorithm: signatureAlgorithm,
            keySize: keySize,
            fingerprint: fingerprint
        )
    }
    
    // MARK: - Certificate Parsing Helpers
    
    private func getCertificateValue(certificate: SecCertificate, key: CFString) -> String? {
        var error: Unmanaged<CFError>?
        let keys = [key] as CFArray
        guard let values = SecCertificateCopyValues(certificate, keys, &error) as? [CFString: Any],
              let value = values[key] as? [CFString: Any],
              let label = value[kSecPropertyKeyLabel] as? String else {
            return nil
        }
        return label
    }
    
    private func getCertificateIssuer(certificate: SecCertificate) -> String? {
        var error: Unmanaged<CFError>?
        guard let values = SecCertificateCopyValues(certificate, nil, &error) as? [CFString: Any] else {
            return nil
        }
        
        // Look for issuer information in the certificate values
        for (key, value) in values {
            if CFStringCompare(key, kSecOIDX509V1IssuerName, []) == .compareEqualTo {
                if let issuerDict = value as? [CFString: Any],
                   let issuerValue = issuerDict[kSecPropertyKeyValue] as? [[CFString: Any]] {
                    var issuerComponents: [String] = []
                    for component in issuerValue {
                        if let label = component[kSecPropertyKeyLabel] as? String,
                           let value = component[kSecPropertyKeyValue] as? String {
                            issuerComponents.append("\(label): \(value)")
                        }
                    }
                    return issuerComponents.joined(separator: ", ")
                }
            }
        }
        return nil
    }
    
    private func getCertificateValidityDates(certificate: SecCertificate) -> (Date?, Date?) {
        var error: Unmanaged<CFError>?
        guard let values = SecCertificateCopyValues(certificate, nil, &error) as? [CFString: Any] else {
            return (nil, nil)
        }
        
        var validFrom: Date?
        var validTo: Date?
        
        for (key, value) in values {
            if CFStringCompare(key, kSecOIDX509V1ValidityNotBefore, []) == .compareEqualTo {
                if let dateDict = value as? [CFString: Any],
                   let dateValue = dateDict[kSecPropertyKeyValue] as? Date {
                    validFrom = dateValue
                }
            } else if CFStringCompare(key, kSecOIDX509V1ValidityNotAfter, []) == .compareEqualTo {
                if let dateDict = value as? [CFString: Any],
                   let dateValue = dateDict[kSecPropertyKeyValue] as? Date {
                    validTo = dateValue
                }
            }
        }
        
        return (validFrom, validTo)
    }
    
    private func getCertificateSerialNumber(certificate: SecCertificate) -> String? {
        var error: Unmanaged<CFError>?
        let keys = [kSecOIDX509V1SerialNumber] as CFArray
        guard let values = SecCertificateCopyValues(certificate, keys, &error) as? [CFString: Any],
              let serialDict = values[kSecOIDX509V1SerialNumber] as? [CFString: Any],
              let serialData = serialDict[kSecPropertyKeyValue] as? Data else {
            return nil
        }
        
        return serialData.map { String(format: "%02x", $0) }.joined(separator: ":")
    }
    
    private func getCertificateSignatureAlgorithm(certificate: SecCertificate) -> String? {
        var error: Unmanaged<CFError>?
        let keys = [kSecOIDX509V1SignatureAlgorithm] as CFArray
        guard let values = SecCertificateCopyValues(certificate, keys, &error) as? [CFString: Any],
              let algDict = values[kSecOIDX509V1SignatureAlgorithm] as? [CFString: Any],
              let algorithm = algDict[kSecPropertyKeyValue] as? String else {
            return nil
        }
        return algorithm
    }
    
    private func getCertificateKeySize(certificate: SecCertificate) -> String? {
        guard let publicKey = SecCertificateCopyKey(certificate) else { return nil }
        
        guard let attributes = SecKeyCopyAttributes(publicKey) as? [CFString: Any],
              let keySize = attributes[kSecAttrKeySizeInBits] as? NSNumber else {
            return nil
        }
        
        return "\(keySize) bits"
    }
    
    private func getCertificateFingerprint(certificate: SecCertificate) -> String? {
        let data = SecCertificateCopyData(certificate)
        let bytes = CFDataGetBytePtr(data)
        let length = CFDataGetLength(data)
        
        var digest = [UInt8](repeating: 0, count: Int(CC_SHA256_DIGEST_LENGTH))
        CC_SHA256(bytes, CC_LONG(length), &digest)
        
        return digest.map { String(format: "%02x", $0) }.joined(separator: ":")
    }
}

// Import for CC_SHA256
import CommonCrypto
