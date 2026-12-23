import Foundation

/// 换头像，和网页设置页的头像上传一致：裁成 100×100 的 PNG 按表单上传，检查和提示照搬网页
enum Avatars {
    /// 网页裁出来的头像边长
    static let size = 100

    private static let maxSourceKB = 10240
    private static let uploadPath = "/api/avatar/upload"
    private static let tooSoon = 429
    private static let uploadedStatuses: Set<Int> = [200, 201]

    /// 传好后网页头像组件里的原话
    static let uploadedText = "上传成功"

    /// 选的文件能不能用：type 是文件的类型，bytes 是文件大小
    static func fileProblem(type: String?, bytes: Int) -> String? {
        guard let type, type.contains("image") else { return "仅限图片格式" }
        if Double(bytes) / 1024 > Double(maxSourceKB) { return "单文件大小不能超过 \(maxSourceKB)kb" }
        return nil
    }

    /// 原图够不够大，width、height 是原图的像素
    static func sizeProblem(width: Int, height: Int) -> String? {
        width < size || height < size ? "图片最低像素为（宽*高）：\(size)*\(size)" : nil
    }

    /// 网页的表单：两个固定字段，再是裁好的 PNG，字段名 img
    static func request(png: Data) -> SiteRequest {
        SiteRequest(
            path: uploadPath,
            body: nil,
            headers: [Requests.challengeHeader: Requests.challengeToken],
            form: SiteForm(
                fields: [SiteForm.Field(name: "token", value: "123456798"), SiteForm.Field(name: "name", value: "avatar")],
                file: SiteFile(field: "img", name: "img.png", type: "image/png", bytes: png)
            )
        )
    }

    /// 上传完按状态码判断，网页不看回复内容。没成功时抛出带网页原话的 `SiteRefusal`
    static func checkUploaded(status: Int) throws {
        if uploadedStatuses.contains(status) { return }
        throw SiteRefusal(status == tooSoon ? "上传时间最短间隔为一分钟" : "图片上传失败")
    }
}
