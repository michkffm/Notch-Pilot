/// The first recognized startup option wins. A regular launch shows no separate window.
public enum LaunchDestination: Equatable {
    case menuBar, dashboard, fileShelf

    public init(arguments: some Sequence<String>) {
        for argument in arguments {
            switch argument {
            case "--dashboard": self = .dashboard; return
            case "--file-shelf": self = .fileShelf; return
            default: continue
            }
        }
        self = .menuBar
    }
}
