#!/bin/bash
# 编出免代理直连用的 Rust 库：iPhone、模拟器（苹果芯片）、Mac 各一份，合成 SeekXKit 用的 XCFramework；
# 再按编进去的库重新生成开源许可页上 Rust 库的许可证原文（依赖变了时这份文件跟着变，和代码一起提交）。
# 第一次编 iOS 版之前、这个目录里的代码改过以后运行；要先装 Rust（rustup）和 aarch64-apple-ios、aarch64-apple-ios-sim 两个目标
set -euo pipefail
cd "$(dirname "$0")"

cargo="${CARGO:-$HOME/.cargo/bin/cargo}"
output=../SeekXKit/Frameworks/SeekXTLS.xcframework
licenses=../SeekXKit/Sources/SeekXAccount/Resources/Texts/license_rust_crates.txt
targets=(aarch64-apple-ios aarch64-apple-ios-sim aarch64-apple-darwin)

export IPHONEOS_DEPLOYMENT_TARGET=17.0
export MACOSX_DEPLOYMENT_TARGET=14.0

libraries=()
for target in "${targets[@]}"; do
    "$cargo" build --locked --release --target "$target"
    libraries+=(-library "target/$target/release/libseekx_tls.a" -headers include)
done

rm -rf "${output:?}"
xcodebuild -create-xcframework "${libraries[@]}" -output "$output"
CARGO="$cargo" python3 -I licenses.py "$licenses"
