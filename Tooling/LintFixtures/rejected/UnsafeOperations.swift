import Dispatch

func forceUnwrap(_ value: Int?) -> Int {
    value!
}

func forceCast(_ value: Any) -> Int {
    value as! Int
}

func forceTry(_ operation: () throws -> Int) -> Int {
    try! operation()
}

func blockMainQueue() {
    DispatchQueue.main.sync {}
}
