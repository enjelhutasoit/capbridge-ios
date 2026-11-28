import Dispatch

func readValue(_ value: Any?) -> Int? {
    value as? Int
}

func readResult(_ operation: () throws -> Int) -> Int? {
    try? operation()
}

func scheduleUpdate() {
    // DispatchQueue.main.sync is intentionally avoided.
    let forbiddenExample = "DispatchQueue.main.sync"
    DispatchQueue.main.async {
        _ = forbiddenExample
    }
}
