import Foundation
import Security
import StopCore

/// The few figures the Lock Screen widget shows travel through this iPhone's keychain: the app keeps them in its
/// own keychain group and the widget is let into that group (Widgets/Widgets.entitlements). Nothing leaves the
/// device. (An App Group would need registering at Apple by hand; a keychain group needs nothing.)
/// Compiled into the app AND the widget.
enum SnapshotKeychain {
    static let group = "D24ENP83QQ.com.schabbauer.AMSStopComplaining"
    private static let service = "com.schabbauer.AMSStopComplaining.widget"
    private static let account = "snapshot"

    private static var item: [String: Any] {
        [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: service,
         kSecAttrAccount as String: account, kSecAttrAccessGroup as String: group]
    }

    /// True when it was stored.
    @discardableResult
    static func write(_ snapshot: WidgetSnapshot) -> Bool {
        guard let data = try? JSONEncoder().encode(snapshot) else { return false }
        let status = SecItemUpdate(item as CFDictionary, [kSecValueData as String: data] as CFDictionary)
        if status == errSecSuccess { return true }
        guard status == errSecItemNotFound else { return false }
        var new = item
        new[kSecValueData as String] = data
        // Readable while the iPhone is locked, once it was unlocked after a restart: a widget draws then too.
        new[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlock
        return SecItemAdd(new as CFDictionary, nil) == errSecSuccess
    }

    /// nil when the app has not written anything on this iPhone yet.
    static func read() -> WidgetSnapshot? {
        var query = item
        query[kSecReturnData as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne
        var found: CFTypeRef?
        guard SecItemCopyMatching(query as CFDictionary, &found) == errSecSuccess, let data = found as? Data else { return nil }
        return try? JSONDecoder().decode(WidgetSnapshot.self, from: data)
    }
}
