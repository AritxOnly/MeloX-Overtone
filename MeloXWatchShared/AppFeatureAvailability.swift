import Foundation

enum AppFeatureAvailability {
    private static let isDistributionBuild: Bool = {
        #if DEBUG
            return false
        #else
            let distributionID = "top.aritxonly.overtone"
            guard let id = Bundle.main.bundleIdentifier else { return true }
            return id == distributionID || id.hasPrefix(distributionID + ".")
        #endif
    }()

    static let showsLibraryDownloads = !isDistributionBuild

    static let downloads: Bool = {
        guard isDistributionBuild else { return true }
        let setting = Bundle.main.object(forInfoDictionaryKey: "OvertoneDisableDownloads") as? String
        return setting?.uppercased() == "NO"
    }()
}
