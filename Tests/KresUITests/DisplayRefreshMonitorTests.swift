import Testing
@testable import KresUI

@MainActor
@Suite("Display Refresh Monitor")
struct DisplayRefreshMonitorTests {
    @Test("60 Hz display caps interval at 1/60s")
    func standardRefreshRate() {
        let interval = DisplayRefreshMonitor.preferredFrameInterval(
            maxRefreshRate: 60,
            reduceMotion: false,
            batterySaver: false
        )
        #expect(interval == 1.0 / 60.0)
        #expect(!DisplayRefreshMonitor(initialRefreshRate: 60).isHighRefreshRate)
    }

    @Test("120 Hz and 144 Hz displays unlock native cadence (nil)")
    func highRefreshRate() {
        for rate in [90, 120, 144, 240] {
            let interval = DisplayRefreshMonitor.preferredFrameInterval(
                maxRefreshRate: rate,
                reduceMotion: false,
                batterySaver: false
            )
            #expect(interval == nil)
            #expect(DisplayRefreshMonitor(initialRefreshRate: rate).isHighRefreshRate)
        }
    }

    @Test("Battery Saver throttles all displays to 30 fps")
    func batterySaverThrottle() {
        for rate in [60, 120, 144] {
            let interval = DisplayRefreshMonitor.preferredFrameInterval(
                maxRefreshRate: rate,
                reduceMotion: false,
                batterySaver: true
            )
            #expect(interval == 1.0 / 30.0)
        }
    }

    @Test("Reduce Motion takes precedence and throttles to 15 fps")
    func reduceMotionPrecedence() {
        for rate in [60, 120, 144] {
            let interval = DisplayRefreshMonitor.preferredFrameInterval(
                maxRefreshRate: rate,
                reduceMotion: true,
                batterySaver: false
            )
            #expect(interval == 1.0 / 15.0)

            let bothInterval = DisplayRefreshMonitor.preferredFrameInterval(
                maxRefreshRate: rate,
                reduceMotion: true,
                batterySaver: true
            )
            #expect(bothInterval == 1.0 / 15.0)
        }
    }

    @Test("Zero or negative refresh rate safely falls back to 60 Hz")
    func invalidRefreshRateFallback() {
        let monitor = DisplayRefreshMonitor(initialRefreshRate: 0)
        #expect(monitor.maxRefreshRate == 1)
        #expect(monitor.preferredFrameInterval(reduceMotion: false, batterySaver: false) == 1.0 / 60.0)
    }
}
