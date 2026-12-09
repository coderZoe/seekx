import SeekXData

/// 编辑面板用到的工具：上传图片、插入投票和收款码，和按账号记住的编辑器选择。跟着页面（不跟着面板）活：关掉面板后没传完的图片照样传完、插进草稿
public final class EditorTools {
    let uploads: ImageUploads
    let voteMaker: VoteMaker
    let payments: Payments
    let choices: EditorChoices

    public init(forum: Forum) {
        uploads = ImageUploads(host: forum.imageHost)
        voteMaker = VoteMaker(votes: forum.votes)
        payments = forum.payments
        choices = forum.editorChoices
    }
}
