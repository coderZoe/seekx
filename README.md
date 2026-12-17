# SeekX

开源的 NodeSeek 第三方客户端。

支持 Android 8.0 及以上版本、iOS 16 及以上版本。

## 构建

### Android

需要 JDK 21 及以上版本和 Android SDK。

```bash
cd android
./gradlew :app:assembleDebug
```

生成的安装包位于 `android/app/build/outputs/apk/debug/`。

### iOS

需要 Xcode 26 和 [Rust](https://rustup.rs)。免代理直连和 iOS 16 上的 App 代理用的连接库是 Rust 写的，第一次构建前、`ios/SeekXTLS` 里的代码改过以后，先编一次：

```bash
rustup target add aarch64-apple-ios aarch64-apple-ios-sim
ios/SeekXTLS/build.sh
```

然后用 Xcode 打开 `ios/SeekX.xcodeproj` 构建。

## 许可证

本项目以 GNU 通用公共许可证第 3 版（GPL-3.0）发布，详见 [LICENSE](LICENSE)。
