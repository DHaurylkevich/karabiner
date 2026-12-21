import AppKit
import HotKey


final class HotKeyService {
    private var hotKey: HotKey?

    func register(onPress: @escaping () -> Void) {
        let hotKey = HotKey(
            key: .p,
            modifiers: [.option]
        )

        hotKey.keyDownHandler = onPress
        self.hotKey = hotKey
    }
}
