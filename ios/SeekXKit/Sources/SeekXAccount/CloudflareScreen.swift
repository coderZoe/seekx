import SeekXData
import SeekXUI
import SwiftUI

/// 第一张卡离标题栏多远，和 Telegram、邮箱这些设置页一样
private let topGap: CGFloat = 12
private let spinnerSize: CGFloat = 18
/// 左滑露出的"删除"有多宽，和浏览历史一样
private let deleteWidth: CGFloat = 84
/// 多选时行前面的圆圈和地址隔多远
private let pickGap: CGFloat = 16

/// 直连用的 Cloudflare 节点：自动优选（默认，用测速最快的那个），或者点列表里测得通的一个固定用它。
/// 节点列表固定，进来时还没测过就测一次，测速时每行原地转圈、测完一行出一行；"寻找更快的地址"在这台手机的网络上找比现有的快的加到最后，"添加地址"自己加。
/// 删除照浏览历史：左滑删一个，"节点"右边的"选择"进多选一次删几个，删完能撤销；只剩一个、或者全选上时不能删。
/// 多选时左上角的返回是退出多选，这时不能从左边缘滑回上一页
public struct CloudflareScreen: View {
    private let forum: Forum
    @ObservedObject private var scanProgress: NodeScanProgress
    @ObservedObject private var network: NetworkConfig
    private let onBack: () -> Void
    @State private var toasts = ToastState()
    @State private var swipes = SwipeGroup()
    @State private var picking = false
    @State private var picked: Set<String> = []
    @State private var adding = false
    @State private var scrolled = false

    public init(forum: Forum, onBack: @escaping () -> Void) {
        self.forum = forum
        scanProgress = forum.network.scanProgress
        network = forum.network
        self.onBack = onBack
    }

    public var body: some View {
        let nodes = network.nodes
        let addresses = nodes.map(\.address)
        let pickedCount = picked.filter(addresses.contains).count
        let fixed = if case .fixed(let address) = network.cloudflare { address } else { String?.none }
        let busy = network.measuringNodes || scanProgress.scan != nil
        VStack(spacing: 0) {
            TopBar(lined: scrolled, color: Theme.groupedBackground) {
                Text("Cloudflare 地址").textStyle(.titleLarge)
            } navigation: {
                BackButton { if picking { stopPicking() } else { onBack() } }
            }
            RefreshScroll(scrolled: $scrolled, refresh: nil) { _ in
                VStack(spacing: 0) {
                    GroupCard {
                        ChoiceRow(title: "自动优选", subtitle: "当前：\(network.autoNode)", chosen: network.cloudflare == .auto) {
                            network.chooseCloudflare(.auto)
                        }
                    }
                    .padding(.top, topGap)
                    GroupTitle("节点", action: picking ? "完成" : "选择") {
                        if picking { stopPicking() } else { startPicking() }
                    }
                    ForEach(Array(nodes.enumerated()), id: \.element.address) { index, node in
                        NodeRow(
                            node: node,
                            first: index == 0,
                            last: picking && index == nodes.count - 1,
                            chosen: node.address == fixed,
                            removable: nodes.count > 1,
                            picking: picking,
                            picked: picked.contains(node.address),
                            swipes: swipes
                        ) {
                            if picking {
                                picked.toggle(node.address)
                            } else if node.ms != nil {
                                network.chooseCloudflare(.fixed(node.address))
                            }
                        } onRemove: {
                            remove([node.address])
                        }
                    }
                    if !picking {
                        VStack(spacing: 0) {
                            SettingDivider()
                            ActionRow(network.measuringNodes && scanProgress.scan == nil ? "正在测速…" : "重新测速", color: Theme.primary, enabled: !busy, action: network.measureCloudflare)
                        }
                        .background(Theme.groupedCard, in: groupRowShape(first: false, last: true))
                        .padding(.horizontal, groupCardMargin)
                        .pageWidth()
                        GroupCard {
                            ScanRow(scan: scanProgress.scan, enabled: !busy, action: findFaster)
                            SettingDivider()
                            ValueRow("添加地址", value: nil, action: { adding = true })
                        }
                        .padding(.top, groupCardGap)
                    }
                }
                .onGeometryChange(for: CGFloat.self, of: { $0.frame(in: .refreshScroll).minY }) { _ in swipes.close() }
                .padding(.bottom, 16)
            }
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if picking {
                let all = pickedCount == addresses.count
                PickBar(
                    all: all,
                    deleteText: all ? "至少留一个" : pickedCount > 0 ? "删除 \(pickedCount) 个" : "删除",
                    deletable: pickedCount > 0 && !all,
                    onToggleAll: { picked = all ? [] : Set(addresses) },
                    onDelete: {
                        remove(picked)
                        stopPicking()
                    }
                )
                .transition(.move(edge: .bottom))
            }
        }
        .background(Theme.groupedBackground)
        .overlay { ToastHost(toasts) }
        .navigationBarBackButtonHidden(picking)
        .modal(isPresented: $adding) { AddAddress(onSubmit: network.addNode) }
        .task {
            if !nodes.contains(where: { $0.measuring || $0.result != nil }) { network.measureCloudflare() }
        }
    }

    private func startPicking() {
        swipes.close()
        withAnimation(.rising) { picking = true }
    }

    private func stopPicking() {
        withAnimation(.rising) {
            picking = false
            picked = []
        }
    }

    /// 删掉这几个，提示里能撤销
    private func remove(_ targets: Set<String>) {
        let removed = withAnimation { network.removeNodes(targets) }
        guard let removal = removed else { return }
        let message = removal.count == 1 ? "已删除这个地址" : "已删除 \(removal.count) 个地址"
        toasts.show(.done(message) { withAnimation { network.restoreNodes(removal) } })
    }

    private func findFaster() {
        Task {
            guard let added = await network.findFasterNodes() else { return }
            toasts.show(added > 0 ? .done("加了 \(added) 个更快的地址") : .hint("没找到比现在更快的地址"))
        }
    }
}

/// 节点的一行：地址，右边正在测时转圈，测完写用时，不能用时写卡在哪，固定用的打勾；能删时左滑露出删除。
/// 多选时前面是选中用的圆圈，不能左滑。first、last 决定圆角和顶上的细线
private struct NodeRow: View {
    let node: CloudflareNode
    let first: Bool
    let last: Bool
    let chosen: Bool
    let removable: Bool
    let picking: Bool
    let picked: Bool
    let swipes: SwipeGroup
    let onClick: () -> Void
    let onRemove: () -> Void

    var body: some View {
        SwipeAction(
            id: node.address,
            group: swipes,
            label: "删除",
            color: Theme.destructiveTile,
            contentColor: Theme.destructive,
            width: deleteWidth,
            shape: groupRowShape(first: first, last: last),
            enabled: removable && !picking,
            onAction: onRemove,
            onClick: onClick
        ) {
            HStack(spacing: 0) {
                if picking {
                    PickMark(picked: picked)
                        .padding(.leading, pickGap)
                        .transition(.move(edge: .leading).combined(with: .opacity))
                }
                VStack(spacing: 0) {
                    if !first { SettingDivider() }
                    SettingRow(node.address) { trailing }
                }
            }
            .background(Theme.groupedCard)
            .accessibilityAddTraits(picking && picked || !picking && chosen ? .isSelected : [])
        }
        .padding(.horizontal, groupCardMargin)
        .pageWidth()
    }

    @ViewBuilder
    private var trailing: some View {
        if node.measuring {
            ArcSpinner(size: spinnerSize)
        } else if case .failed(let step, let failure) = node.result {
            Text(failureSummary(step, failure)).textStyle(.bodyMedium).foregroundStyle(Theme.destructive)
        } else if let ms = node.ms {
            Text(verbatim: "\(ms) ms").textStyle(.bodyMedium).foregroundStyle(Theme.onSurfaceVariant)
        }
        if chosen, !picking { ChosenMark() }
    }
}

/// "寻找更快的地址"：主题色的字，点了开始找；正在找时前面转圈、右边写测到第几个，测速或正在找时点不了
private struct ScanRow: View {
    let scan: NodeScan?
    let enabled: Bool
    let action: () -> Void

    var body: some View {
        let tint = enabled ? Theme.primary : Theme.outline
        Button(action: action) {
            Group {
                if let scan {
                    SettingRow("正在寻找更快的地址", tint: tint) {
                        ArcSpinner(size: spinnerSize)
                    } trailing: {
                        Text(verbatim: "\(scan.done) / \(scan.total)").textStyle(.bodyMedium).foregroundStyle(Theme.onSurfaceVariant)
                    }
                } else {
                    SettingRow("寻找更快的地址", tint: tint) { EmptyView() }
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.highlight)
        .disabled(!enabled)
    }
}

/// 添加一个节点地址：打开就能输入；没加进去时留着框、写明原因
private struct AddAddress: View {
    let onSubmit: (String) -> NodeAdding
    @State private var text = ""
    @State private var problem: String?
    @FocusState private var focused: Bool
    @EnvironmentObject private var modal: ModalPresentation

    var body: some View {
        AlertDialog(title: "添加地址", actions: [
            DialogAction("取消"),
            DialogAction("添加", closes: false, action: submit),
        ]) {
            VStack(alignment: .leading, spacing: 6) {
                FormField(text: $text, placeholder: "IPv4 地址")
                    .keyboardType(.decimalPad)
                    .focused($focused)
                    .onSubmit(submit)
                if let problem {
                    Text(problem).textStyle(.bodySmall).foregroundStyle(Theme.destructive)
                }
            }
            .multilineTextAlignment(.leading)
            .padding(.top, 10)
        }
        .onAppear { focused = true }
    }

    private func submit() {
        problem = onSubmit(text).problem
        if problem == nil { modal.dismiss() }
    }
}
