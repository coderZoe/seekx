@_spi(SiteAccess) import SeekXCore
import Combine
import Foundation

/// 直连时用哪个 Cloudflare 节点：自动挑测速最快的，或者固定用列表里的一个
public enum CloudflareChoice: Equatable, Sendable {
    case auto
    case fixed(String)

    /// 固定用的那个，自动时为 nil
    public var address: String? {
        if case .fixed(let address) = self { address } else { nil }
    }
}

/// 节点列表里的一个：measuring 时正在测；result 是上次测的，握完了手（能用）或者卡住的那一步，还没测过时为 nil
public struct CloudflareNode: Identifiable, Sendable {
    public let address: String
    public let measuring: Bool
    public let result: StepResult?

    public var id: String { address }

    /// 能用时连接加握手用了多久
    public var ms: Int? {
        if case .handshaken(let ms, _) = result { return ms }
        return nil
    }
}

/// 正在找更快的节点：测到第几个、一共要测几个
public struct NodeScan: Equatable, Sendable {
    public let done: Int
    public let total: Int
}

/// 删掉的几个节点，交给 `CloudflareNodes.restore` 能撤销；removed 是删前的位置和地址，fixed、best 是删前固定用的、自动优选挑中的、也被删了的那个
public struct NodeRemoval: Sendable {
    let removed: [(offset: Int, element: String)]
    let fixed: String?
    let best: String?

    public var count: Int { removed.count }
}

/// 直连用的 Cloudflare 节点：列表、测速、自动优选或固定用一个、找更快的；自动优选时，开始直连、换了网络、直连的请求连不上时在后台测速换节点
public final class CloudflareNodes: ObservableObject {
    /// 用哪个节点
    @Published public private(set) var choice: CloudflareChoice {
        didSet { onInUseChange() }
    }

    /// 节点列表，按加进来的先后
    @Published private var addresses: [String] {
        didSet { onInUseChange() }
    }

    /// 测得最快的能用的节点
    @Published private var best: String? {
        didSet { onInUseChange() }
    }

    @Published private var results: [String: StepResult] = [:]
    @Published private var measuringAddresses: Set<String> = []

    /// 找更快的节点测到哪了，没在找时为 nil
    @Published public private(set) var scan: NodeScan?

    /// 直连时连的节点可能换了，要重新算走的路
    var onInUseChange: () -> Void = {}

    private let saved: NetworkSettings
    private let probe: SiteProbe
    /// 正在给整个列表测速或者找更快的，这时不再开始另一次
    private var busy = false
    private var measuredAt: ContinuousClock.Instant?

    init(saved: NetworkSettings, probe: SiteProbe) {
        self.saved = saved
        self.probe = probe
        let addresses = saved.nodes
        self.addresses = addresses
        choice = saved.fixed.flatMap { addresses.contains($0) ? .fixed($0) : nil } ?? .auto
        best = saved.best.flatMap { addresses.contains($0) ? $0 : nil }
    }

    /// 自动优选用的节点：测得最快的，还没测出来时用列表里的第一个
    public var auto: String {
        best ?? addresses[0]
    }

    /// 直连时连的节点：固定的那个，或者自动优选的
    var inUse: String {
        choice.address ?? auto
    }

    /// 节点列表，按加进来的先后
    public var list: [CloudflareNode] {
        addresses.map { CloudflareNode(address: $0, measuring: measuringAddresses.contains($0), result: results[$0]) }
    }

    /// 正在给节点测速
    public var measuring: Bool {
        !measuringAddresses.isEmpty
    }

    public func choose(_ choice: CloudflareChoice) {
        saved.fixed = choice.address
        self.choice = choice
    }

    /// 把 text 加进列表、马上测一次；不是 IPv4 地址、已经在列表里时不加，返回给用户看的原因
    public func add(_ text: String) -> String? {
        guard let address = ipv4(text) else { return "不是 IPv4 地址" }
        if addresses.contains(address) { return "已经在列表里了" }
        save(addresses + [address])
        Task {
            await measure([address])
            pickBest()
        }
        return nil
    }

    /// 从列表里删掉这几个，至少留一个，一个都留不下时不删、返回 nil；固定用的被删时改回自动优选，自动优选挑的被删时重新挑。
    /// 返回的交给 `restore` 能撤销
    public func remove(_ targets: Set<String>) -> NodeRemoval? {
        let removed = addresses.enumerated().filter { targets.contains($0.element) }.map { (offset: $0.offset, element: $0.element) }
        if removed.isEmpty || removed.count == addresses.count { return nil }
        let fixed = choice.address.flatMap { targets.contains($0) ? $0 : nil }
        let removedBest = best.flatMap { targets.contains($0) ? $0 : nil }
        save(addresses.filter { !targets.contains($0) })
        if fixed != nil { choose(.auto) }
        if removedBest != nil {
            saved.best = nil
            best = nil
            pickBest()
        }
        return NodeRemoval(removed: removed, fixed: fixed, best: removedBest)
    }

    /// 撤销删除：删掉的放回原来的位置；删前固定用的、自动优选挑中的是其中一个时，改回用它
    public func restore(_ removal: NodeRemoval) {
        var restored = addresses
        for (offset, address) in removal.removed where !restored.contains(address) {
            restored.insert(address, at: min(offset, restored.count))
        }
        save(restored)
        if let fixed = removal.fixed { choose(.fixed(fixed)) }
        if let best = removal.best { keepBest(best) }
    }

    /// 在这台手机的网络上找更快的节点：Cloudflare 公布的地址段每一块挑一个地址（`CloudflareRanges.spread`），先只测连接，
    /// 连得最快的 `scanHandshakes` 个再真握手，同时把列表里的也重测一遍；握得了手、比列表里最快的还快的，最多 `scanAddsMax` 个按快慢加到列表最后。
    /// 只往列表里加，不删不换已有的，找完再挑一次自动优选的；返回加了几个，正在测速或正在找时不找，返回 nil
    public func findFaster() async -> Int? {
        guard !busy else { return nil }
        busy = true
        defer {
            busy = false
            scan = nil
        }
        let candidates = CloudflareRanges.spread()
        let total = candidates.count + scanHandshakes
        var done = 0
        scan = NodeScan(done: 0, total: total)
        let reached = await connectAll(candidates) {
            done += 1
            self.scan = NodeScan(done: done, total: total)
        }
        let shortlist = reached.sorted { $0.ms < $1.ms }.prefix(scanHandshakes).map(\.address)
        done = candidates.count + scanHandshakes - shortlist.count
        scan = NodeScan(done: done, total: total)
        async let listed: Void = measure(addresses)
        var shaken: [(address: String, result: StepResult)] = []
        await withTaskGroup(of: (String, StepResult).self) { group in
            for address in shortlist {
                group.addTask { (address, await self.probe.reach(address, host: NodeSeek.host, timeout: cloudflareTimeout)) }
            }
            for await (address, result) in group {
                done += 1
                scan = NodeScan(done: done, total: total)
                if result.handshakeMs != nil { shaken.append((address, result)) }
            }
        }
        await listed
        let fastest = addresses.compactMap { results[$0].flatMap(\.handshakeMs) }.min()
        let faster = shaken
            .compactMap { found in found.result.handshakeMs.map { (address: found.address, result: found.result, ms: $0) } }
            .filter { found in !addresses.contains(found.address) && (fastest.map { found.ms < $0 } ?? true) }
            .sorted { $0.ms < $1.ms }
            .prefix(scanAddsMax)
        for found in faster { results[found.address] = found.result }
        if !faster.isEmpty { save(addresses + faster.map(\.address)) }
        pickBest()
        return faster.count
    }

    /// 给列表里的节点测速；正在测速或正在找更快的节点时不再开始
    public func measureAll() {
        guard !busy else { return }
        busy = true
        Task {
            await measure(addresses)
            pickBest()
            busy = false
        }
    }

    /// 自动优选时测一次速
    func measureIfAuto() {
        if choice == .auto { measureAll() }
    }

    /// 直连的请求连不上：自动优选时在后台重新测速，离上次测速不到 `nodeRemeasureGap` 时不测
    func onTrouble() {
        guard choice == .auto else { return }
        if let measuredAt, ContinuousClock.now - measuredAt < nodeRemeasureGap { return }
        measureAll()
    }

    /// 同时测这几个节点（正在测的不再测），测完一个出一个。不换自动优选的，由调用的地方测完再挑
    private func measure(_ targets: [String]) async {
        measuredAt = .now
        let started = targets.filter { !measuringAddresses.contains($0) }
        measuringAddresses.formUnion(started)
        await withTaskGroup(of: (String, StepResult).self) { group in
            for address in started {
                group.addTask { (address, await self.probe.reach(address, host: NodeSeek.host, timeout: cloudflareTimeout)) }
            }
            for await (address, result) in group {
                results[address] = result
                measuringAddresses.remove(address)
            }
        }
    }

    /// 同时连这几个地址（最多 `scanParallel` 个一起），只连不握手，测完一个调一次 progress；返回连上了的和用时
    private func connectAll(_ targets: [String], progress: @escaping () -> Void) async -> [(address: String, ms: Int)] {
        var reached: [(address: String, ms: Int)] = []
        await withTaskGroup(of: (String, Int?).self) { group in
            var pending = targets.makeIterator()
            for _ in 0..<scanParallel {
                guard let address = pending.next() else { break }
                group.addTask { (address, await self.probe.connectMs(address, timeout: scanConnectTimeout)) }
            }
            for await (address, ms) in group {
                progress()
                if let ms { reached.append((address, ms)) }
                if let next = pending.next() {
                    group.addTask { (next, await self.probe.connectMs(next, timeout: scanConnectTimeout)) }
                }
            }
        }
        return reached
    }

    /// 列表里测得最快的能用的记成自动优选的；一个都不能用时留着原来的
    private func pickBest() {
        guard let fastest = addresses.compactMap({ address in results[address].flatMap(\.handshakeMs).map { (address, $0) } }).min(by: { $0.1 < $1.1 }) else { return }
        keepBest(fastest.0)
    }

    /// 自动优选用 address，记在本机
    private func keepBest(_ address: String) {
        saved.best = address
        best = address
    }

    private func save(_ list: [String]) {
        saved.nodes = list
        addresses = list
    }
}

private extension StepResult {
    /// 握完了手时连接加握手用了多久
    var handshakeMs: Int? {
        if case .handshaken(let ms, _) = self { return ms }
        return nil
    }
}
