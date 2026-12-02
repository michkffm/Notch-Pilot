import Foundation

@main
struct CheckSharedBattery {
    @MainActor
    static func main() {
        final class State {
            var reads = 0
            var starts = 0
            var stops = 0
            var update: (@MainActor () -> Void)?
        }
        let state = State()
        let monitor = BatteryMonitor(read: {
            state.reads += 1
            return nil
        }, observe: { update in
            precondition(state.update == nil, "Overlapping battery subscriptions")
            state.starts += 1
            state.update = update
            return {
                state.stops += 1
                state.update = nil
            }
        })

        let menu = UUID(), dashboard = UUID()
        monitor.attach(menu)
        monitor.attach(menu)
        monitor.attach(dashboard)
        precondition(state.reads == 1 && state.starts == 1)
        state.update?()
        precondition(state.reads == 2)
        monitor.detach(menu)
        monitor.detach(menu)
        precondition(state.stops == 0)
        state.update?()
        precondition(state.reads == 3)
        monitor.detach(dashboard)
        precondition(state.stops == 1 && state.update == nil)
        monitor.attach(menu)
        precondition(state.starts == 2 && state.reads == 4)
        monitor.detach(menu)
        precondition(state.stops == 2)
        print("Shared battery observer lifecycle passed.")
    }
}
