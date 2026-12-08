import Photos
import UIKit

/// 存图进相册的结果：存好了、图没下载下来、存进相册没成、没有"添加照片"的权限
enum PhotoSaveResult {
    case saved, notDownloaded, notWritten, notAllowed

    /// 给用户的提示；没有权限时另外弹框，不在这里
    var toast: Toast? {
        switch self {
        case .saved: .done("已保存到相册")
        case .notDownloaded: .failed("图片没有下载下来，没能保存")
        case .notWritten: .failed("没能存进相册")
        case .notAllowed: nil
        }
    }
}

/// 把图片原来的文件存进相册。要"添加照片"的权限，第一次存时系统会问；相册认不出的格式转成 PNG 再存
func saveToPhotos(_ file: Data?) async -> PhotoSaveResult {
    guard let file else { return .notDownloaded }
    let status = await PHPhotoLibrary.requestAuthorization(for: .addOnly)
    guard status == .authorized || status == .limited else { return .notAllowed }
    if await addToPhotos(file) { return .saved }
    guard let png = UIImage(data: file)?.pngData(), await addToPhotos(png) else { return .notWritten }
    return .saved
}

/// 存一张图的文件进相册，相册不认时返回 false。相册在它自己的后台线程上执行改动，所以这段不限定在主线程
nonisolated private func addToPhotos(_ file: Data) async -> Bool {
    do {
        try await PHPhotoLibrary.shared().performChanges {
            PHAssetCreationRequest.forAsset().addResource(with: .photo, data: file, options: nil)
        }
        return true
    } catch {
        return false
    }
}
