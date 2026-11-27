import SwiftUI
import AVFoundation

@main
struct StreamApp: App {
    init() {
        // Lets video/audio keep playing with the screen locked, in PiP, and over AirPlay.
        try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .moviePlayback)
        try? AVAudioSession.sharedInstance().setActive(true)
    }

    var body: some Scene {
        WindowGroup {
            ContentView()
        }
    }
}
