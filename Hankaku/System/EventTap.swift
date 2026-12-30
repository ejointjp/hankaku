import CoreGraphics
import Foundation
import os

/// CGEventTapの作成と後始末を受け持つ。
///
/// 判断は`handler`（メインアクター）に任せ、ここではCGEventの読み書きだけをする。
final class EventTap {
    enum StartError: Error {
        /// タップかRunLoopソースを作れない。主にアクセシビリティ権限がないとき
        case creationFailed
    }

    private let handler: (TapEvent) -> SpaceAction
    private var port: CFMachPort?
    private var runLoopSource: CFRunLoopSource?
    /// タップが動いている間、Cのコールバックの`refcon`が指すこのインスタンスを保持する。
    ///
    /// 動いている間はタップが`EventTap`を保持する。`stop()`で解放する。
    /// 動かしたまま手放しても、コールバックが解放済みのインスタンスを触らないようにするため。
    private var retainedSelf: Unmanaged<EventTap>?

    init(handler: @escaping (TapEvent) -> SpaceAction) {
        self.handler = handler
    }

    func start() throws(StartError) {
        guard port == nil else { return }
        let types: [CGEventType] = [.keyDown, .keyUp, .leftMouseDown, .rightMouseDown, .otherMouseDown]
        let mask = types.reduce(CGEventMask(0)) { $0 | (CGEventMask(1) << $1.rawValue) }
        // 作れなかったときに釣り合わせて解放するので、先に保持しておく。
        let retained = Unmanaged.passRetained(self)
        guard
            let port = CGEvent.tapCreate(
                tap: .cgSessionEventTap,
                place: .headInsertEventTap,
                options: .defaultTap,
                eventsOfInterest: mask,
                callback: eventTapCallback,
                userInfo: retained.toOpaque()
            )
        else {
            retained.release()
            Log.eventTap.error("CGEventTapを作成できない（アクセシビリティ権限を確認）")
            throw .creationFailed
        }
        guard let source = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, port, 0) else {
            // RunLoopに載せられないタップを有効のまま残すと、キー入力が止まってしまう。
            CGEvent.tapEnable(tap: port, enable: false)
            CFMachPortInvalidate(port)
            retained.release()
            Log.eventTap.error("イベントタップのRunLoopソースを作成できない")
            throw .creationFailed
        }
        // メインのRunLoopに登録するので、コールバックは常にメインスレッドで呼ばれる。
        CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
        CGEvent.tapEnable(tap: port, enable: true)
        self.port = port
        runLoopSource = source
        retainedSelf = retained
    }

    func stop() {
        guard let port else { return }
        CGEvent.tapEnable(tap: port, enable: false)
        if let runLoopSource {
            CFRunLoopRemoveSource(CFRunLoopGetMain(), runLoopSource, .commonModes)
        }
        CFMachPortInvalidate(port)
        self.port = nil
        runLoopSource = nil
        // タップが無効になってから手放す。この呼び出し自体は呼び出し元の参照が支える。
        let retained = retainedSelf
        retainedSelf = nil
        retained?.release()
    }

    /// コールバックの処理が遅れたり、ユーザーの入力でOSがタップを止めたりしたとき。
    fileprivate func reenable() {
        guard let port else { return }
        Log.eventTap.warning("イベントタップが無効化されたので再有効化する")
        CGEvent.tapEnable(tap: port, enable: true)
        // 無効だった間のキーは届いていないので、変換状態の推定を捨ててもらう。
        // 対応するイベントはないので、戻り値（処理）は使わない。
        _ = handler(.tapResumed)
    }

    fileprivate func handle(_ event: TapEvent) -> SpaceAction {
        handler(event)
    }
}

nonisolated extension KeyModifiers {
    init(eventFlags flags: CGEventFlags) {
        var modifiers: KeyModifiers = []
        if flags.contains(.maskShift) { modifiers.insert(.shift) }
        if flags.contains(.maskControl) { modifiers.insert(.control) }
        if flags.contains(.maskAlternate) { modifiers.insert(.option) }
        if flags.contains(.maskCommand) { modifiers.insert(.command) }
        if flags.contains(.maskSecondaryFn) { modifiers.insert(.function) }
        self = modifiers
    }
}

nonisolated extension CGEvent {
    /// キーボード配列から見た、そのキーが打つ文字（IMEを通す前）
    fileprivate var typedCharacters: String {
        var length = 0
        var buffer = [UniChar](repeating: 0, count: 4)
        keyboardGetUnicodeString(maxStringLength: buffer.count, actualStringLength: &length, unicodeString: &buffer)
        return String(utf16CodeUnits: buffer, count: min(length, buffer.count))
    }

    /// コールバックの外へ渡すためにSendableな値へ写す。対象外のイベントはnil。
    fileprivate func tapEvent(type: CGEventType) -> TapEvent? {
        switch type {
        case .keyDown:
            .keyDown(
                keyCode: getIntegerValueField(.keyboardEventKeycode),
                modifiers: KeyModifiers(eventFlags: flags),
                characters: typedCharacters
            )
        case .keyUp:
            .keyUp(keyCode: getIntegerValueField(.keyboardEventKeycode))
        case .leftMouseDown, .rightMouseDown, .otherMouseDown:
            .mouseDown
        default:
            nil
        }
    }
}

/// CGEventTapに渡すCの関数。
///
/// RunLoopソースをメインのRunLoopに登録しているので、呼ばれるのは常にメインスレッド。
/// CGEventはメインアクターの中へ持ち込まず、判断に要る値だけを`TapEvent`にして渡す。
nonisolated private func eventTapCallback(
    proxy: CGEventTapProxy,
    type: CGEventType,
    event: CGEvent,
    refcon: UnsafeMutableRawPointer?
) -> Unmanaged<CGEvent>? {
    guard let refcon else { return Unmanaged.passUnretained(event) }
    // メインスレッドで同期的に使うだけなので、アクターをまたいでも競合しない。
    nonisolated(unsafe) let pointer = refcon

    if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
        MainActor.assumeIsolated {
            Unmanaged<EventTap>.fromOpaque(pointer).takeUnretainedValue().reenable()
        }
        return Unmanaged.passUnretained(event)
    }
    guard let tapEvent = event.tapEvent(type: type) else { return Unmanaged.passUnretained(event) }
    let action = MainActor.assumeIsolated {
        Unmanaged<EventTap>.fromOpaque(pointer).takeUnretainedValue().handle(tapEvent)
    }
    switch action {
    case .passThrough:
        break
    case .insertHalfWidthSpace:
        replaceWithHalfWidthSpace(event)
    }
    return Unmanaged.passUnretained(event)
}

/// Spaceのキーイベントが入力する文字を半角スペース（U+0020）に差し替える（設計書の方式B）。
///
/// Phase 0で、この差し替えがApple標準IMEに効くことを確かめてある。
///
/// Shift+Spaceのshiftは外さない。Shift+Spaceに全角を入れていた頃は、IMEに別の扱いをさせない
/// ために外していたが、両方とも半角にした今は外す理由がない。外すと、テキスト欄の外の
/// Shift+Space（ブラウザの1画面上へなど）の意味が変わってしまう。
/// shiftを残しても半角になることを実機で確認する（docs/phase0-findings.mdのPhase 1の記録）。
/// 全角になるなら、shiftを外す処理に戻す。
nonisolated private func replaceWithHalfWidthSpace(_ event: CGEvent) {
    let characters: [UniChar] = [0x0020]
    event.keyboardSetUnicodeString(stringLength: characters.count, unicodeString: characters)
}
