import Combine
import PhotosUI
import SeekXCore
import SeekXData
import SeekXEditor
import SeekXUI
import SwiftUI

/// 图床管理的数据：授权、我的图片、选择、上传和删除；当前账号授权过就取图片，授权状态变了跟着重取或清掉
final class ImageHostModel: ObservableObject {
    let toasts = ToastState()
    let auth: ImageHostAuth
    /// 我的图片，按图床给的顺序，还没取到时为 nil
    @Published private(set) var images: [HostedImage]?
    /// 一次都没取到时给用户看的原因
    @Published private(set) var failure: String?
    /// 在选择时是选中的图片编号，不在选择时为 nil
    @Published private(set) var selected: Set<String>?
    @Published private(set) var uploading = false

    private let host: ImageHost
    private var loading: Task<Void, Never>?
    private var deleting = false

    init(host: ImageHost) {
        self.host = host
        auth = ImageHostAuth(host: host)
    }

    var authorized: Bool { host.authorized }

    /// 授权状态变了（打开时、授权成功、密钥用不了、换账号）：授权过就取图片，没有就清掉
    func authorizationChanged() {
        selected = nil
        if host.authorized { load() } else { images = nil }
    }

    /// 重新取图片；已经有图片时没取到，图片不动，只提示一句
    func load() {
        failure = nil
        loading?.cancel()
        loading = Task { [weak self, host] in
            do {
                let list = try await host.images()
                guard !Task.isCancelled else { return }
                self?.images = list
            } catch {
                guard !Task.isCancelled else { return }
                if self?.images == nil { self?.failure = error.userMessage } else { self?.toasts.show(.failed(error.userMessage)) }
            }
        }
    }

    func startSelecting() {
        selected = []
    }

    func endSelecting() {
        selected = nil
    }

    /// 换成新的选中（选择时点一张、划过几张）
    func select(_ ids: Set<String>) {
        selected = ids
    }

    /// 长按一张：进入选择并选中它
    func longPress(_ id: String) {
        selected = [id]
    }

    /// 都选了时全部取消，否则全选
    func toggleAll() {
        let all = Set((images ?? []).map(\.id))
        selected = selected == all ? [] : all
    }

    /// 一张张传上去，传完、或者有一张没传成时重新取图片，已经传上去的显示出来
    func upload(_ items: [PhotosPickerItem]) {
        guard !items.isEmpty, !uploading else { return }
        uploading = true
        Task { [weak self, host] in
            do {
                for item in items {
                    _ = try await host.upload { try await item.loadTransferable(type: Data.self) }
                }
                self?.toasts.show(.done("已上传"))
            } catch is CancellationError {
            } catch {
                self?.toasts.show(.failed(error.userMessage))
            }
            self?.uploading = false
            self?.load()
        }
    }

    /// 一张张删，删掉一张就从格子和选择里去掉；全删完退出选择
    func delete(_ ids: [String]) {
        guard !deleting else { return }
        deleting = true
        Task { [weak self, host] in
            do {
                for id in ids {
                    try await host.delete(id)
                    self?.images?.removeAll { $0.id == id }
                    self?.selected?.remove(id)
                }
                self?.selected = nil
                self?.toasts.show(.done("已删除"))
            } catch is CancellationError {
            } catch {
                self?.toasts.show(.failed(error.userMessage))
            }
            self?.deleting = false
        }
    }
}

/// 在看大图的那一组的第几张
private struct Viewing: Identifiable {
    let id = UUID()
    let index: Int
}

/// 要删的几张，确认后才删
private struct Doomed: Identifiable {
    let id = UUID()
    let images: [HostedImage]
}

/// 图床管理：NodeImage 上传过的图按图床给的顺序排成缩略图格子，右上角上传和"选择"；点一张看大图，长按大图能复制链接、删除；
/// 长按格子里的一张进入选择并选中它；选择时点一张选一张，横着划过几张连着选（系统"照片"那样），下面是全选、复制链接、删除。没授权时先授权
public struct ImageHostScreen: View {
    private let onBack: () -> Void
    @ObservedObject private var imageHost: ImageHost
    @StateObject private var model: ImageHostModel
    @State private var asking = false
    @State private var picking = false
    @State private var picked: [PhotosPickerItem] = []
    @State private var viewing: Viewing?
    @State private var doomed: Doomed?
    @State private var scrolled = false

    public init(forum: Forum, onBack: @escaping () -> Void) {
        self.onBack = onBack
        imageHost = forum.imageHost
        _model = StateObject(wrappedValue: ImageHostModel(host: forum.imageHost))
    }

    public var body: some View {
        let selected = model.selected
        VStack(spacing: 0) {
            if let selected {
                TopBar(lined: scrolled) {
                    Text(verbatim: "已选 \(selected.count) 张").textStyle(.titleLarge)
                } navigation: {
                    PlainIconButton("退出选择", action: model.endSelecting) { Image(icon: .close) }
                } actions: {
                    PlainTextButton("完成", action: model.endSelecting)
                }
            } else {
                TopBar(lined: scrolled) {
                    Text("图床管理").textStyle(.titleLarge)
                } navigation: {
                    BackButton(action: onBack)
                } actions: {
                    if model.authorized {
                        PlainIconButton("上传图片", action: { picking = true }) { Image("addPhoto", bundle: .module).sized(24) }
                            .disabled(model.uploading)
                        PlainTextButton("选择", action: model.startSelecting)
                            .disabled(model.images?.isEmpty ?? true)
                    }
                }
            }
            content
                .frame(maxHeight: .infinity, alignment: .top)
            if let selected, let images = model.images {
                SelectionBar(allSelected: selected.count == images.count, count: selected.count, onSelectAll: selectAll) {
                    let urls = images.filter { selected.contains($0.id) }.map(\.url)
                    Clipboard.copy(urls.joined(separator: "\n"), toasts: model.toasts)
                } onDelete: {
                    doomed = Doomed(images: images.filter { selected.contains($0.id) })
                }
            }
        }
        .navigationBarBackButtonHidden(selected != nil)
        .background(Theme.surface)
        .overlay { ToastHost(model.toasts) }
        .photosPicker(isPresented: $picking, selection: $picked, selectionBehavior: .ordered, matching: .images)
        .onChange(of: picked) { items in
            guard !items.isEmpty else { return }
            model.upload(items)
            picked = []
        }
        .modal(isPresented: $asking) { ImageAuthDialog(auth: model.auth) }
        .modal(item: $viewing) { [model] viewing in
            let shown = model.images ?? []
            ImageViewer(urls: shown.map(\.url), start: viewing.index, copyable: true) { index in
                if shown.indices.contains(index) { doomed = Doomed(images: [shown[index]]) }
            }
        }
        .modal(item: $doomed) { [model] doomed in
            ActionPanel(message: "确定要删除 \(doomed.images.count) 张图片吗？此操作不可撤销。", actions: [
                DialogAction("删除", destructive: true) { model.delete(doomed.images.map(\.id)) },
            ])
        }
        .onAppear(perform: model.authorizationChanged)
        .onChange(of: model.authorized) { _ in model.authorizationChanged() }
    }

    @ViewBuilder
    private var content: some View {
        if !model.authorized {
            ListNote("还没有授权 NodeImage 图床", action: "授权") { asking = true }.padding(.top, 32)
        } else if let images = model.images {
            if images.isEmpty {
                ListNote("还没有图片").padding(.top, 32)
            } else {
                ImageGrid(
                    images: images,
                    selected: model.selected,
                    uploading: model.uploading,
                    scrolled: $scrolled,
                    onOpen: { viewing = Viewing(index: $0) },
                    onSelect: { ids in
                        Haptic.selectionChanged.play()
                        model.select(ids)
                    },
                    onLongPress: { id in
                        Haptic.longPress.play()
                        model.longPress(id)
                    }
                )
                .ignoresSafeArea(.container, edges: model.selected == nil ? .bottom : [])
            }
        } else if let failure = model.failure {
            ListNote(failure, action: "重试", perform: model.load).padding(.top, 32)
        } else {
            ListLoading().padding(.top, 24)
        }
    }

    /// 全选或全部取消：选中的变了，和点选一张一样震一下
    private func selectAll() {
        Haptic.selectionChanged.play()
        model.toggleAll()
    }
}

/// 选择时最下面一条：全选（都选了时是取消全选）、复制链接、删除（带张数），没选中时后两个不能点
private struct SelectionBar: View {
    let allSelected: Bool
    let count: Int
    let onSelectAll: () -> Void
    let onCopy: () -> Void
    let onDelete: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            Rectangle().fill(Theme.hairline).frame(height: 1)
            HStack {
                PlainTextButton(allSelected ? "取消全选" : "全选", action: onSelectAll)
                Spacer(minLength: 8)
                PlainTextButton("复制链接", action: onCopy).disabled(count == 0)
                Spacer(minLength: 8)
                PlainTextButton(count > 0 ? "删除 (\(count))" : "删除", color: Theme.destructive, action: onDelete).disabled(count == 0)
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
        }
        .background(Theme.surface, ignoresSafeAreaEdges: .bottom)
    }
}
