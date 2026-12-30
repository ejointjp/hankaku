import Testing

@testable import Hankaku

@Suite("LoginItemRepair")
struct LoginItemRepairTests {

    @Test("オフなら何もせず、記録も消す")
    func disabled() {
        let decision = LoginItemRepair.decide(isEnabled: false, isInApplicationsFolder: true, isPending: true)
        #expect(decision == LoginItemRepair.Decision(reregister: false, isPending: false))
    }

    @Test("オンのまま外で起動したら、登録し直しを記録する")
    func launchedOutside() {
        let decision = LoginItemRepair.decide(isEnabled: true, isInApplicationsFolder: false, isPending: false)
        #expect(decision == LoginItemRepair.Decision(reregister: false, isPending: true))
    }

    @Test("記録があれば、中で起動したときに登録し直して記録を消す")
    func repairInside() {
        let decision = LoginItemRepair.decide(isEnabled: true, isInApplicationsFolder: true, isPending: true)
        #expect(decision == LoginItemRepair.Decision(reregister: true, isPending: false))
    }

    @Test("記録がなければ、中で起動しても登録し直さない")
    func nothingToRepair() {
        let decision = LoginItemRepair.decide(isEnabled: true, isInApplicationsFolder: true, isPending: false)
        #expect(decision == LoginItemRepair.Decision(reregister: false, isPending: false))
    }
}
