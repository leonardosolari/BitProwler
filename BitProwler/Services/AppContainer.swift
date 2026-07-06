import Foundation
import Combine

@MainActor
final class AppContainer: ObservableObject {

    static let shared = AppContainer()

    let prowlarrService: ProwlarrAPIService
    let qbittorrentService: QBittorrentAPIService

    let prowlarrManager: GenericServerManager<ProwlarrServer>
    let qbittorrentManager: GenericServerManager<QBittorrentServer>
    let recentPathsManager: RecentPathsManager
    let searchHistoryManager: SearchHistoryManager
    
    let filterViewModel: FilterViewModel
    
    private let keychainService: KeychainProtocol
    let userDefaults: UserDefaults
    
    init() {
        let arguments = ProcessInfo.processInfo.arguments
        let isUITesting = arguments.contains("-UITesting")
        let shouldClearData = arguments.contains("-shouldClearUserDefaults")
        
        if isUITesting {
            self.userDefaults = UserDefaults(suiteName: "UITestParams")!
            if shouldClearData {
                self.userDefaults.removePersistentDomain(forName: "UITestParams")
            }
            self.keychainService = StubKeychain()
            
            #if UITESTING
            let scenario = UITestScenario(from: arguments)
            (self.prowlarrService, self.qbittorrentService) = UITestDependencyFactory.createMockServices(for: scenario, from: arguments)
            #else
            fatalError("UITesting flag is set but not in a UITESTING build configuration.")
            #endif
        } else {
            self.userDefaults = .standard
            self.keychainService = KeychainService()
            self.prowlarrService = ProwlarrService(urlSession: .shared)
            self.qbittorrentService = QBittorrentService(urlSession: .shared)
        }
        
        self.prowlarrManager = GenericServerManager<ProwlarrServer>(
            keychainService: keychainService,
            userDefaults: userDefaults
        )
        
        self.qbittorrentManager = GenericServerManager<QBittorrentServer>(
            keychainService: keychainService,
            userDefaults: userDefaults
        )
        
        self.recentPathsManager = RecentPathsManager(userDefaults: userDefaults)
        self.searchHistoryManager = SearchHistoryManager(userDefaults: userDefaults)
        
        self.filterViewModel = FilterViewModel(userDefaults: userDefaults)
        
        #if UITESTING
        if isUITesting {
            UITestDependencyFactory.setupServers(
                from: arguments,
                prowlarrManager: prowlarrManager,
                qbittorrentManager: qbittorrentManager
            )
        }
        #endif
    }
    
    func userDefaultsForTest() -> UserDefaults {
        let arguments = ProcessInfo.processInfo.arguments
        let isUITesting = arguments.contains("-UITesting")
        
        if isUITesting {
            return self.userDefaults
        } else {
            return .standard
        }
    }
}
