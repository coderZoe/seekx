/// 同一件事一次只做一份：后来的排队，等前面的做完再做。在主线程上用，`lock` 和 `unlock` 成对调
final class AsyncLock {
    private var busy = false
    private var waiting: [CheckedContinuation<Void, Never>] = []

    func lock() async {
        guard busy else {
            busy = true
            return
        }
        await withCheckedContinuation { waiting.append($0) }
    }

    /// 交给排在最前面的，没有人排队时空出来
    func unlock() {
        if waiting.isEmpty {
            busy = false
        } else {
            waiting.removeFirst().resume()
        }
    }
}
