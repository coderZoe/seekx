@_spi(SiteAccess) import SeekXCore
import Foundation

extension SiteForm {
    /// 照网页的 FormData 拼出的内容和它的类型：字段按顺序，最后是文件
    func multipart() -> (body: Data, type: String) {
        let boundary = "----SeekXFormBoundary" + UUID().uuidString.replacingOccurrences(of: "-", with: "")
        var body = Data()
        func line(_ text: String) { body.append(Data((text + "\r\n").utf8)) }
        for field in fields {
            line("--\(boundary)")
            line("Content-Disposition: form-data; name=\"\(field.name)\"")
            line("")
            line(field.value)
        }
        line("--\(boundary)")
        line("Content-Disposition: form-data; name=\"\(file.field)\"; filename=\"\(file.name)\"")
        line("Content-Type: \(file.type)")
        line("")
        body.append(file.bytes)
        line("")
        line("--\(boundary)--")
        return (body, "multipart/form-data; boundary=\(boundary)")
    }
}
