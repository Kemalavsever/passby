import SwiftData
import SwiftUI

@main
struct PassbyApp: App {
    private let container: ModelContainer
    @State private var session: AppSession
    @State private var permissions = PermissionsManager()
    @State private var proximity = ProximityEngine()
    @State private var display = DisplayLink()
    @State private var notifications = NotificationService()
    @Environment(\.scenePhase) private var scenePhase

    init() {
        let container = Self.makeContainer()
        self.container = container
        _session = State(initialValue: AppSession(context: container.mainContext))
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(session)
                .environment(permissions)
                .environment(proximity)
                .environment(display)
                .environment(notifications)
                .modelContainer(container)
                .tint(Palette.primary)
                .preferredColorScheme(.light)
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { permissions.refresh() }
        }
    }

    /// Şema geliştirme sırasında değişirse eski yerel veritabanını silip yeniden oluşturur.
    private static func makeContainer() -> ModelContainer {
        let schema = Schema(PassbySchema.models)
        let configuration = ModelConfiguration(schema: schema)
        if let container = try? ModelContainer(for: schema, configurations: configuration) {
            return container
        }
        let url = configuration.url
        for suffix in ["", "-shm", "-wal"] {
            try? FileManager.default.removeItem(at: URL(fileURLWithPath: url.path + suffix))
        }
        do {
            return try ModelContainer(for: schema, configurations: configuration)
        } catch {
            fatalError("Yerel veritabanı açılamadı: \(error)")
        }
    }
}
