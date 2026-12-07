import UIKit

/// 顶栏是 app 自己画的，系统的导航栏藏着；系统在导航栏藏着时不让从左边缘往右滑返回，这里接回来：有上一页时就能滑，和系统导航栏显示时一样
extension UINavigationController: @retroactive UIGestureRecognizerDelegate {
    override open func viewDidLoad() {
        super.viewDidLoad()
        interactivePopGestureRecognizer?.delegate = self
    }

    public func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
        viewControllers.count > 1
    }
}
