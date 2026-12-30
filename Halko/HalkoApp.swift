import HalkoCore
import HealthKit
import SwiftData
import SwiftUI
import UserNotifications

@main
struct HalkoApp: App {
    @UIApplicationDelegateAdaptor private var delegate: AppDelegate
    private let container: ModelContainer
    @State private var liveSession: LiveSessionStore
    @State private var permissions: Permissions
    @State private var recorder: WorkoutRecorder
    @Environment(\.scenePhase) private var scenePhase
    private let activities: SessionActivities
    // Hands the watch app its workouts, for as long as the app runs.
    private let watch: WatchLink?
    // The session in progress shared with the watch.
    private let live: LiveLink?

    init() {
        do {
            #if DEBUG
            if DemoData.isRequested {
                // The device's own session in progress, its Health, its settings and its lock screen are never
                // touched either.
                self.init(
                    container: try DemoData.container(),
                    liveSession: LiveSessionStore(fileURL: nil),
                    permissions: Permissions(health: nil, defaults: nil),
                    recorder: WorkoutRecorder.demo(),
                    showsActivity: false,
                    linksWatch: false
                )
                return
            }
            #endif
            // The logs kept by the versions up to 0.7.21.
            for key in ["restSoundLog", "workoutLog"] {
                UserDefaults.standard.removeObject(forKey: key)
            }
            let health = HKHealthStore.isHealthDataAvailable() ? HKHealthStore() : nil
            let container = try HalkoStore.container()
            self.init(
                container: container,
                liveSession: LiveSessionStore(fileURL: LiveSessionStore.defaultFileURL),
                permissions: Permissions(health: health, defaults: .standard),
                recorder: WorkoutRecorder(health: health),
                showsActivity: true,
                linksWatch: true
            )
        } catch {
            fatalError("Cannot open the local database: \(error)")
        }
    }

    private init(container: ModelContainer, liveSession: LiveSessionStore, permissions: Permissions, recorder: WorkoutRecorder, showsActivity: Bool, linksWatch: Bool) {
        ChosenTheme.tintWindows(from: .standard)
        let activities = SessionActivities(container: container, store: liveSession, recorder: recorder, showsActivity: showsActivity)
        // The buttons of the session outside the app run here, even with the app in the background.
        SessionControl.handler = { action in
            await activities.apply(action)
        }
        self.container = container
        self.activities = activities
        if linksWatch {
            let live = LiveLink(container: container, store: liveSession, recorder: recorder)
            // The app may have been launched in the background by a workout on the watch: no view is there to do it.
            live.onReceived = {
                await activities.refresh()
            }
            recorder.listenForWatch()
            self.live = live
            watch = WatchLink(container: container, live: live)
        } else {
            live = nil
            watch = nil
        }
        // The workout left running when the app stopped, at once: relaunched in the background, no view may come.
        recorder.recover(sessionID: liveSession.state?.sessionID)
        _liveSession = State(initialValue: liveSession)
        _permissions = State(initialValue: permissions)
        _recorder = State(initialValue: recorder)
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .modifier(ChosenUnits())
                .modifier(ChosenTheme())
                .environment(liveSession)
                .environment(permissions)
                .environment(recorder)
                .task {
                    await ExerciseLibrary.install(in: container)
                }
                // Outside the app: the Live Activity and the end of the rest.
                .task(id: OutsideKey(state: liveSession.state, heartRate: recorder.heartRate.map { Int($0.rounded()) }, watchRecords: recorder.otherDeviceRecords, onScreen: scenePhase == .active)) {
                    await activities.refresh()
                }
        }
        .modelContainer(container)
    }
}

// What the session shows outside the app depends on.
private struct OutsideKey: Equatable {
    let state: LiveState?
    let heartRate: Int?
    let watchRecords: Bool
    // Back on screen, the sound of a rest that iOS refused in the background waits for its end again.
    let onScreen: Bool
}

// In the app, the end of the rest only rings: the session shows it already.
final class AppDelegate: NSObject, UIApplicationDelegate, UNUserNotificationCenterDelegate {
    func application(_ application: UIApplication, didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
        UNUserNotificationCenter.current().delegate = self
        return true
    }

    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification) async -> UNNotificationPresentationOptions {
        [.sound]
    }
}
