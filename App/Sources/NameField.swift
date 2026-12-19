import SwiftUI
import UIKit

/// The player's name: wraps like a vertical field (#146), and cuts input past `limit` in the text view itself, which
/// UIKit redraws at once. A SwiftUI field skipped the redraw when the cut value equaled the old one (#175).
struct NameField: UIViewRepresentable {
    @Binding var text: String
    let placeholder: String
    let limit: Int
    @Environment(\.theme) private var theme

    /// `new` without line breaks, cut to `limit` characters; a full `old` rejects the edit instead of losing its end.
    static func edited(old: String, new: String, limit: Int) -> String {
        let cut = String(new.filter { !$0.isNewline }.prefix(limit))
        return old.count == limit && cut.count == limit && cut != new ? old : cut
    }

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeUIView(context: Context) -> UITextView {
        let view = UITextView()
        view.delegate = context.coordinator
        view.isScrollEnabled = false
        view.font = .preferredFont(forTextStyle: .body)
        view.textColor = .label
        view.adjustsFontForContentSizeCategory = true
        view.backgroundColor = .clear
        view.textContainerInset = .zero
        view.textContainer.lineFragmentPadding = 0
        view.returnKeyType = .done
        view.accessibilityIdentifier = "playerName"
        view.accessibilityLabel = placeholder
        view.text = text
        context.coordinator.old = text
        return view
    }

    func updateUIView(_ view: UITextView, context: Context) {
        context.coordinator.parent = self
        // Only on a change, so the caret stays where it is.
        if view.text != text {
            view.text = text
            context.coordinator.old = text
        }
        view.tintColor = UIColor(theme.formTint)
    }

    func sizeThatFits(_ proposal: ProposedViewSize, uiView: UITextView, context: Context) -> CGSize? {
        guard let width = proposal.width, width.isFinite else { return nil }
        return CGSize(width: width, height: uiView.sizeThatFits(CGSize(width: width, height: .greatestFiniteMagnitude)).height)
    }

    final class Coordinator: NSObject, UITextViewDelegate {
        var parent: NameField
        /// The text after the last accepted edit.
        var old = ""
        /// The selection before the current edit, restored when the edit is rejected.
        private var selection = NSRange(location: 0, length: 0)

        init(_ parent: NameField) { self.parent = parent }

        func textView(_ textView: UITextView, shouldChangeTextIn range: NSRange, replacementText text: String) -> Bool {
            // Return ends editing; a pasted line break is dropped in textViewDidChange.
            guard text == "\n" else { return true }
            textView.resignFirstResponder()
            return false
        }

        func textViewDidChangeSelection(_ textView: UITextView) {
            if textView.markedTextRange == nil { selection = textView.selectedRange }
        }

        func textViewDidChange(_ textView: UITextView) {
            // Cut once an IME composition ends, not in the middle of it.
            guard textView.markedTextRange == nil else { return }
            let new = textView.text ?? ""
            let result = NameField.edited(old: old, new: new, limit: parent.limit)
            if result != new {
                let restore = result == old ? selection : nil
                textView.text = result
                textView.selectedRange = restore ?? NSRange(location: (result as NSString).length, length: 0)
            }
            old = result
            selection = textView.selectedRange
            parent.text = result
        }
    }
}

#if DEBUG
extension NameField {
    /// Self-check for `edited(old:new:limit:)`, run at launch: the app target has no test target.
    static func checkEdits() {
        let full = "abcdefghijklmnopqrstuvwxyz123456"
        let short = String(full.prefix(31))
        assert(edited(old: "", new: full + "7890ABCD", limit: 32) == full)
        assert(edited(old: full, new: "X" + full, limit: 32) == full)
        assert(edited(old: "Anna", new: "Anna\n", limit: 32) == "Anna")
        assert(edited(old: short, new: short + "👩🏽‍💻e\u{301}", limit: 32) == short + "👩🏽‍💻")
        assert(edited(old: "Bo", new: "Bob", limit: 32) == "Bob")
    }
}
#endif
