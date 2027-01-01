#if os(iOS)
import SwiftUI

/// A key on an iPad's keyboard that works without holding another one down.
struct PadKey {
    var title: String
    var input: String
    var action: () -> Void

    init(_ title: String, _ input: String, action: @escaping () -> Void) { (self.title, self.input, self.action) = (title, input, action) }
}

extension View {
    /// The first arrow press only reaches the system's own way of moving around by keyboard, and ⌘A belongs to its Select All,
    /// so a shortcut on a button can't count on either. This can.
    func hearsKeys(_ keys: [PadKey], selectAll: (() -> Void)? = nil) -> some View {
        background { if !keys.isEmpty { PadKeys(keys: keys, all: selectAll).accessibilityHidden(true) } }
    }
}

/// Has the keyboard whenever no text box does, to hear these keys before the system uses them.
private struct PadKeys: UIViewRepresentable {
    var keys: [PadKey]
    var all: (() -> Void)?

    func makeUIView(context: Context) -> Listener { Listener() }
    func updateUIView(_ view: Listener, context: Context) { (view.keys, view.all) = (keys, all) }

    final class Listener: UIView {
        var keys: [PadKey] = []
        var all: (() -> Void)?
        private var turn: Task<Void, Never>?

        override var canBecomeFirstResponder: Bool { true }
        override var keyCommands: [UIKeyCommand]? {
            keys.map { key in
                let command = UIKeyCommand(title: key.title, action: #selector(press), input: key.input)
                command.wantsPriorityOverSystemBehavior = true
                return command
            }
        }

        override func canPerformAction(_ action: Selector, withSender sender: Any?) -> Bool {
            action == #selector(selectAll) ? all != nil : super.canPerformAction(action, withSender: sender)
        }
        override func selectAll(_ sender: Any?) { all?() }

        override func didMoveToWindow() {
            super.didMoveToWindow()
            NotificationCenter.default.removeObserver(self)
            guard window != nil else { turn?.cancel(); return }
            NotificationCenter.default.addObserver(self, selector: #selector(typingEnded), name: UITextField.textDidEndEditingNotification, object: nil)
            NotificationCenter.default.addObserver(self, selector: #selector(typingEnded), name: UITextView.textDidEndEditingNotification, object: nil)
            listen(after: .zero)
        }

        override func resignFirstResponder() -> Bool {
            defer { listen(after: .milliseconds(300)) }
            return super.resignFirstResponder()
        }

        /// A box can let go and want it right back, as the one for tags does, so this waits its turn.
        private func listen(after pause: Duration) {
            turn?.cancel()
            turn = Task { [weak self] in
                try? await Task.sleep(for: pause)
                guard !Task.isCancelled, let self, window != nil, !isFirstResponder, !(UIResponder.current is UITextInput) else { return }
                becomeFirstResponder()
            }
        }

        @objc private func typingEnded() { listen(after: .milliseconds(300)) }
        @objc private func press(_ command: UIKeyCommand) { keys.first { $0.input == command.input }?.action() }
    }
}

private extension UIResponder {
    private static weak var found: UIResponder?
    /// Whatever has the keyboard.
    static var current: UIResponder? {
        found = nil
        UIApplication.shared.sendAction(#selector(answer), to: nil, from: nil, for: nil)
        return found
    }
    @objc private func answer() { UIResponder.found = self }
}
#endif
