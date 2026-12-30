// Phase 0の検証用プローブ（使い捨て。lint・ビルドの対象外）。
//
// 使い方: build/space-probe [log|swap|inject] [--ax]
//   log    … キーイベントと入力ソースを表示するだけ。書き換えない（listen-onlyのタップ）
//   swap   … Space / Shift+Spaceのshiftフラグを常に反転する。変換中かどうかは見ない
//   inject … Spaceを" "、Shift+Spaceを"　"に差し替える（keyboardSetUnicodeString）
//   --ax   … Spaceを押すたびに、フォーカス中の要素のAX属性を表示する
// 終了はCtrl+C。

import AppKit
import ApplicationServices
import Carbon

// stdoutがパイプ越しで全バッファリングになると、Ctrl+Cで最後の観測が失われるので行バッファにする。
setvbuf(stdout, nil, _IOLBF, 0)

enum Mode: String {
    case log, swap, inject
}

let arguments = CommandLine.arguments.dropFirst()
let mode = arguments.first.flatMap(Mode.init(rawValue:)) ?? .log
let dumpAX = arguments.contains("--ax")
var tapPort: CFMachPort?

func stringProperty(_ source: TISInputSource, _ key: CFString) -> String {
    guard let pointer = TISGetInputSourceProperty(source, key) else { return "nil" }
    return Unmanaged<CFString>.fromOpaque(pointer).takeUnretainedValue() as String
}

func currentInputSource() -> String {
    guard let source = TISCopyCurrentKeyboardInputSource()?.takeRetainedValue() else { return "取得できない" }
    return "\(stringProperty(source, kTISPropertyInputSourceID)) / \(stringProperty(source, kTISPropertyInputModeID))"
}

// セキュア入力（パスワード欄など）が有効だと、キーはイベントタップに届かない。
func secureInputEnabled() -> Bool {
    IsSecureEventInputEnabled()
}

func dumpFocusedElement() {
    let app = NSWorkspace.shared.frontmostApplication?.localizedName ?? "不明"
    let system = AXUIElementCreateSystemWide()
    // AXの問い合わせがタップのコールバック内で長引いて入力を止めないよう、タイムアウトを0.2秒にする。
    AXUIElementSetMessagingTimeout(system, 0.2)
    var focused: CFTypeRef?
    let error = AXUIElementCopyAttributeValue(system, kAXFocusedUIElementAttribute as CFString, &focused)
    guard error == .success, let focused, CFGetTypeID(focused) == AXUIElementGetTypeID() else {
        print("  AX[\(app)]: フォーカス要素なし (AXError \(error.rawValue))")
        return
    }
    let element = unsafeBitCast(focused, to: AXUIElement.self)
    AXUIElementSetMessagingTimeout(element, 0.2)
    var names: CFArray?
    let namesError = AXUIElementCopyAttributeNames(element, &names)
    let attributes = (names as? [String]) ?? []
    print("  AX[\(app)] 属性: \(attributes.joined(separator: ", ")) (AXError \(namesError.rawValue))")
    for name in attributes where ["mark", "range", "selected"].contains(where: { name.localizedCaseInsensitiveContains($0) }) {
        var value: CFTypeRef?
        let valueError = AXUIElementCopyAttributeValue(element, name as CFString, &value)
        print("    \(name) = \(value.map { String(describing: $0) } ?? "nil") (AXError \(valueError.rawValue))")
    }
    var parameterizedNames: CFArray?
    let parameterizedError = AXUIElementCopyParameterizedAttributeNames(element, &parameterizedNames)
    print("  AX[\(app)] パラメータ付き属性: \(((parameterizedNames as? [String]) ?? []).joined(separator: ", ")) (AXError \(parameterizedError.rawValue))")
}

let callback: CGEventTapCallBack = { _, type, event, _ in
    switch type {
    case .tapDisabledByTimeout, .tapDisabledByUserInput:
        if let tapPort { CGEvent.tapEnable(tap: tapPort, enable: true) }
        print("！タップが無効化されたので再有効化した (type \(type.rawValue))")
    case .leftMouseDown:
        print("mouseDown")
    case .keyDown, .keyUp:
        let keyCode = event.getIntegerValueField(.keyboardEventKeycode)
        var length = 0
        var buffer = [UniChar](repeating: 0, count: 4)
        event.keyboardGetUnicodeString(maxStringLength: buffer.count, actualStringLength: &length, unicodeString: &buffer)
        let characters = String(utf16CodeUnits: buffer, count: min(length, buffer.count))
        let shift = event.flags.contains(.maskShift)
        if type == .keyDown {
            print("keyDown code=\(keyCode) chars=\(characters.debugDescription) flags=0x\(String(event.flags.rawValue, radix: 16)) 入力ソース=\(currentInputSource()) secureInput=\(secureInputEnabled())")
        }
        guard keyCode == 49, event.flags.isDisjoint(with: [.maskCommand, .maskControl, .maskAlternate]) else { break }
        if type == .keyDown && dumpAX { dumpFocusedElement() }
        switch mode {
        case .log:
            break
        case .swap:
            event.flags.formSymmetricDifference(.maskShift)
            if type == .keyDown { print("  → shiftを反転（\(shift ? "Shift+Space→Space" : "Space→Shift+Space")）") }
        case .inject:
            let replacement: [UniChar] = [shift ? 0x3000 : 0x0020]
            event.flags.remove(.maskShift)
            event.keyboardSetUnicodeString(stringLength: replacement.count, unicodeString: replacement)
            if type == .keyDown { print("  → \(shift ? "全角" : "半角")スペースに差し替え") }
        }
    default:
        break
    }
    return Unmanaged.passUnretained(event)
}

print("モード: \(mode.rawValue)\(dumpAX ? " + AX" : "")。Ctrl+Cで終了")
print("アクセシビリティ: \(AXIsProcessTrusted() ? "許可済み" : "未許可") / 入力監視: \(CGPreflightListenEventAccess() ? "許可済み" : "未許可") / セキュア入力: \(secureInputEnabled() ? "有効" : "無効")")
print("現在の入力ソース: \(currentInputSource())")

let mask = [CGEventType.keyDown, .keyUp, .leftMouseDown].reduce(CGEventMask(0)) { $0 | (CGEventMask(1) << $1.rawValue) }
tapPort = CGEvent.tapCreate(
    tap: .cgSessionEventTap,
    place: .headInsertEventTap,
    options: mode == .log ? .listenOnly : .defaultTap,
    eventsOfInterest: mask,
    callback: callback,
    userInfo: nil
)
guard let port = tapPort else {
    print("CGEventTapを作成できなかった。ターミナル.appの「入力監視」と「アクセシビリティ」の両方を確認してから再実行する（起動時の行に両方の状態を出している）")
    exit(1)
}
let runLoopSource = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, port, 0)
CFRunLoopAddSource(CFRunLoopGetCurrent(), runLoopSource, .commonModes)
CGEvent.tapEnable(tap: port, enable: true)

DistributedNotificationCenter.default().addObserver(
    forName: Notification.Name(kTISNotifySelectedKeyboardInputSourceChanged as String),
    object: nil,
    queue: .main
) { _ in
    print("入力ソースの変更を通知で受信: \(currentInputSource())")
}

CFRunLoopRun()
