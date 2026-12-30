/// ログイン時の起動の登録先を直すかどうかの判定。
///
/// 同じアプリの別のコピー（DMGの中など）を起動すると、システムがログイン項目の登録先を
/// そのコピーに書き換え、DMGを取り出したあとも消えた場所を指したまま残る（2026-10-19に確認）。
/// 外で起動したことを覚えておき、次にアプリケーションフォルダの中で起動したときに登録し直す。
/// 毎回登録し直さないのは、登録のたびにmacOSがログイン項目の追加を通知するため。
nonisolated enum LoginItemRepair {

    struct Decision: Equatable {
        /// いま登録し直すか
        let reregister: Bool
        /// 次にアプリケーションフォルダの中で起動したときに登録し直すか（保存しておく値）
        let isPending: Bool
    }

    static func decide(isEnabled: Bool, isInApplicationsFolder: Bool, isPending: Bool) -> Decision {
        guard isEnabled else {
            return Decision(reregister: false, isPending: false)
        }
        guard isInApplicationsFolder else {
            return Decision(reregister: false, isPending: true)
        }
        return Decision(reregister: isPending, isPending: false)
    }
}
