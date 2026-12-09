/// app 里用到的一份开源代码或图标：名字、许可证，notice 是项目自己写的版权声明（许可证原文里已经写了时为 nil），file 是包里许可证原文的文件名
struct OpenSource {
    let name: String
    let license: String
    let notice: String?
    let file: String
}

private let apache = "Apache-2.0"
private let mit = "MIT"

/// 打包进 app 的开源库、改写进 app 的开源代码和用到的图标，按名字的字母顺序；加减依赖、搬进别人的代码或图标时一起改，许可证原文放在 Resources/Texts。
/// Rust 库的那份由 ios/SeekXTLS/build.sh 按实际编进去的库生成
let openSource = [
    OpenSource(name: "commonmark-java", license: "BSD-2-Clause", notice: nil, file: "license_commonmark_java"),
    OpenSource(name: "IconPark", license: apache, notice: "Copyright 2019-present Bytedance Inc.", file: "license_apache_2_0"),
    OpenSource(name: "linkify-it", license: mit, notice: nil, file: "license_linkify_it"),
    OpenSource(name: "markdown-it", license: mit, notice: nil, file: "license_markdown_it"),
    OpenSource(name: "Material Design Icons", license: apache, notice: nil, file: "license_apache_2_0"),
    OpenSource(name: "mdurl", license: mit, notice: nil, file: "license_mdurl"),
    OpenSource(name: "Octicons", license: mit, notice: nil, file: "license_octicons"),
    OpenSource(name: "Rust 库（免代理直连）", license: "MIT、Apache-2.0 等", notice: nil, file: "license_rust_crates"),
    OpenSource(name: "SwiftDraw", license: "Zlib", notice: nil, file: "license_swiftdraw"),
    OpenSource(name: "SwiftSoup", license: mit, notice: nil, file: "license_swiftsoup"),
]
