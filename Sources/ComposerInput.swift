import SwiftUI
import AppKit

/// Keep the Return bindings local to the chat editor. Let the input method
/// handle marked (uncommitted) text before treating a key as a chat command.
final class DraftTextView: NSTextView {
    var onEdit: ((String) -> Void)?
    var onSend: (() -> Void)?
    var lastQuote = ""
    private var syncing = false

    override func keyDown(with event: NSEvent) {
        guard (event.keyCode == 36 || event.keyCode == 76), !hasMarkedText() else {
            super.keyDown(with: event)
            return
        }
        let flags = event.modifierFlags.intersection([.shift, .command, .option, .control])
        if flags == .shift {
            // Use the native text operation for selection replacement, UTF-16
            // cursor offsets, undo and scrolling to a newly inserted blank line.
            insertText("\n", replacementRange: selectedRange())
            scrollRangeToVisible(selectedRange())
        } else if flags.isEmpty {
            if !event.isARepeat { onSend?() }
        } else {
            super.keyDown(with: event)
        }
    }

    override func didChangeText() {
        super.didChangeText()
        if !syncing { onEdit?(string) }
    }

    func sync(_ draft: String) {
        guard draft != string, !hasMarkedText() else { return }
        syncing = true
        defer { syncing = false }
        string = draft
        undoManager?.removeAllActions(withTarget: self)
        setSelectedRange(NSRange(location: (draft as NSString).length, length: 0))
        scrollRangeToVisible(selectedRange())
    }
}

struct ComposerInput: NSViewRepresentable {
    @Binding var text: String
    let quote: String
    let send: () -> Void
    private let font = NSFont.systemFont(ofSize: 15)

    func makeNSView(context: Context) -> NSScrollView {
        let scroll = NSScrollView()
        scroll.drawsBackground = false
        scroll.hasVerticalScroller = true
        scroll.autohidesScrollers = true
        scroll.borderType = .noBorder
        let editor = DraftTextView(frame: .zero)
        editor.drawsBackground = false
        editor.isRichText = false
        editor.importsGraphics = false
        editor.font = font
        editor.textColor = .labelColor
        editor.allowsUndo = true
        editor.isAutomaticQuoteSubstitutionEnabled = false
        editor.isAutomaticDashSubstitutionEnabled = false
        editor.isHorizontallyResizable = false
        editor.isVerticallyResizable = true
        editor.minSize = .zero
        editor.maxSize = NSSize(width: CGFloat.greatestFiniteMagnitude, height: CGFloat.greatestFiniteMagnitude)
        editor.autoresizingMask = [.width]
        editor.textContainerInset = NSSize(width: 0, height: 1)
        editor.textContainer?.lineFragmentPadding = 0
        editor.textContainer?.widthTracksTextView = true
        editor.textContainer?.heightTracksTextView = false
        editor.textContainer?.containerSize = editor.maxSize
        editor.setAccessibilityLabel("问 Codex，或输入任务…")
        editor.toolTip = "Enter 发送，Shift + Enter 换行"
        scroll.documentView = editor
        return scroll
    }

    func updateNSView(_ scroll: NSScrollView, context: Context) {
        guard let editor = scroll.documentView as? DraftTextView else { return }
        editor.onEdit = { text = $0 }
        editor.onSend = send
        editor.sync(text)
        if editor.lastQuote != quote && !quote.isEmpty {
            DispatchQueue.main.async { [weak editor] in
                guard let editor, editor.lastQuote == quote else { return }
                editor.window?.makeFirstResponder(editor)
            }
        }
        editor.lastQuote = quote
    }

    func sizeThatFits(_ proposal: ProposedViewSize, nsView: NSScrollView, context: Context) -> CGSize? {
        guard let width = proposal.width, width.isFinite else { return nil }
        let line = ceil(font.ascender - font.descender + font.leading)
        let available = max(1, width - (nsView.scrollerStyle == .legacy ? 16 : 0))
        // Include the insertion line when the draft ends with a newline.
        let size = ((text + "\u{200B}") as NSString).boundingRect(
            with: NSSize(width: available, height: 8 * line),
            options: [.usesLineFragmentOrigin, .usesFontLeading], attributes: [.font: font]
        )
        return CGSize(width: width, height: min(8 * line, max(2 * line, ceil(size.height))) + 4)
    }
}
