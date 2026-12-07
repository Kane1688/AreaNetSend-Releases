import OpenKuiklyIOSRender
import UIKit
import UniformTypeIdentifiers

/// Kuikly resolves the exported name with NSClassFromString and binds setCss_*: properties.
@objc(LocalSendPasteView)
final class LocalSendPasteView: KRView {
    nonisolated static var isSupported: Bool {
        if #available(iOS 16.0, *) { return true }
        return false
    }

    private let importer = LocalSendClipboardImport()
    private var session = -1
    private var generation = 0
    private var busy = false
    private var control: UIControl?
    private var styleChanged = true
    private var foreground = UIColor.systemBlue
    private var background = UIColor.secondarySystemBackground
    private var radius: CGFloat = 10
    @objc dynamic var css_pasteResult: KuiklyRenderCallback? {
        didSet { invalidateRequest() }
    }
    @objc(setCss_pasteSession:) func setPasteSession(_ value: Any?) {
        let next = number(value)?.intValue ?? -1
        if session != next { session = next; invalidateRequest() }
    }
    @objc(setCss_pasteForeground:) func setForeground(_ value: Any?) {
        foreground = opaqueColor(value) ?? .systemBlue
        updateStyle()
    }
    @objc(setCss_pasteBackground:) func setBackground(_ value: Any?) {
        background = opaqueColor(value) ?? .secondarySystemBackground
        updateStyle()
    }
    @objc(setCss_pasteCornerRadius:) func setRadius(_ value: Any?) {
        radius = CGFloat(number(value)?.doubleValue ?? 10)
        updateStyle()
    }
    // UIKit sizes the system paste symbol within the icon-only control.
    @objc(setCss_pasteIconSize:) func setIconSize(_ value: Any?) { setNeedsLayout() }

    override init(frame: CGRect) {
        super.init(frame: frame)
        pasteConfiguration = UIPasteConfiguration(acceptableTypeIdentifiers: [UTType.item.identifier])
    }
    required init?(coder: NSCoder) { fatalError("Kuikly views are created programmatically") }

    override func layoutSubviews() {
        super.layoutSubviews()
        guard #available(iOS 16.0, *) else { return }
        if styleChanged {
            control?.removeFromSuperview()
            let configuration = UIPasteControl.Configuration()
            configuration.displayMode = .iconOnly
            configuration.cornerStyle = .fixed
            configuration.cornerRadius = radius
            configuration.baseForegroundColor = foreground
            configuration.baseBackgroundColor = background
            let paste = UIPasteControl(configuration: configuration)
            paste.target = self
            control = paste
            addSubview(paste)
            styleChanged = false
        }
        control?.frame = bounds
        control?.isUserInteractionEnabled = session >= 0 && css_pasteResult != nil && !busy
    }

    override func paste(itemProviders: [NSItemProvider]) {
        guard session >= 0, !busy, window != nil, css_pasteResult != nil else { return }
        busy = true
        control?.isUserInteractionEnabled = false
        let current = generation
        importer.read(itemProviders, isActive: { [weak self] in self?.generation == current && self?.window != nil },
                      record: LocalSendNativeAdapter.fileRecord) { [weak self] result in
            guard let self, self.generation == current, self.window != nil else { return }
            self.busy = false
            self.setNeedsLayout()
            self.css_pasteResult?(result)
        }
    }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        if window == nil { invalidateRequest() }
    }

    private func invalidateRequest() {
        generation &+= 1
        busy = false
        importer.cancel()
        control?.isUserInteractionEnabled = session >= 0 && css_pasteResult != nil
    }

    private func updateStyle() { styleChanged = true; setNeedsLayout() }
    private func number(_ value: Any?) -> NSNumber? {
        if let number = value as? NSNumber { return number }
        return (value as? String).flatMap(Int64.init).map { NSNumber(value: $0) }
    }
    private func opaqueColor(_ value: Any?) -> UIColor? {
        guard let rgba = number(value)?.uint32Value, rgba >> 24 == 255 else { return nil }
        return UIColor(red: CGFloat((rgba >> 16) & 255) / 255, green: CGFloat((rgba >> 8) & 255) / 255,
                       blue: CGFloat(rgba & 255) / 255, alpha: 1)
    }
}
