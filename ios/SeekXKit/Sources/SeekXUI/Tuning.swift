import Foundation

/* SeekXUI 的可调参数 */

/// 提示留在屏幕上的时间：一句话 2.5 秒读得完；带"撤销"的留 4 秒，给人反应过来再点
let toastDuration: Duration = .milliseconds(2500)
let toastUndoDuration: Duration = .seconds(4)

/// 贴着底边的面板往下拖过自己高度的几成松手就收起，没到就弹回去：四分之一，看得出是要关；甩的时候按系统算出的会滑到哪里算
let panelDismissFraction: CGFloat = 0.25

/// 左滑拉过整行宽度的几成松手就直接执行：一半，比露出操作拉得远得多，不会误碰
let swipeCommitFraction: CGFloat = 0.5
