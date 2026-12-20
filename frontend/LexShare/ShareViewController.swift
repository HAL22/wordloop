import UIKit
import UniformTypeIdentifiers

@objc(ShareViewController)
final class ShareViewController: UIViewController {
    private let titleLabel = UILabel()
    private let detailLabel = UILabel()
    private let openButton = UIButton(type: .system)
    private var didStart = false
    private var didFinish = false
    private var pendingURL = SharedCapture.openURL

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = UIColor(red: 244 / 255, green: 244 / 255, blue: 242 / 255, alpha: 1)
        preferredContentSize = CGSize(width: 0, height: 220)

        titleLabel.text = "Lex"
        titleLabel.font = .systemFont(ofSize: 28, weight: .semibold)
        titleLabel.textColor = UIColor(red: 28 / 255, green: 28 / 255, blue: 30 / 255, alpha: 1)
        titleLabel.translatesAutoresizingMaskIntoConstraints = false

        detailLabel.text = "Opening…"
        detailLabel.font = .systemFont(ofSize: 16)
        detailLabel.textColor = UIColor(red: 88 / 255, green: 88 / 255, blue: 92 / 255, alpha: 1)
        detailLabel.numberOfLines = 0
        detailLabel.translatesAutoresizingMaskIntoConstraints = false

        var configuration = UIButton.Configuration.filled()
        configuration.title = "Open Lex"
        configuration.baseBackgroundColor = UIColor(red: 28 / 255, green: 28 / 255, blue: 30 / 255, alpha: 1)
        configuration.baseForegroundColor = UIColor(red: 244 / 255, green: 244 / 255, blue: 242 / 255, alpha: 1)
        configuration.cornerStyle = .capsule
        configuration.contentInsets = NSDirectionalEdgeInsets(top: 12, leading: 22, bottom: 12, trailing: 22)
        openButton.configuration = configuration
        openButton.isHidden = true
        openButton.addTarget(self, action: #selector(openTapped), for: .touchUpInside)
        openButton.translatesAutoresizingMaskIntoConstraints = false

        view.addSubview(titleLabel)
        view.addSubview(detailLabel)
        view.addSubview(openButton)

        NSLayoutConstraint.activate([
            titleLabel.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 28),
            titleLabel.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 24),
            titleLabel.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -24),
            detailLabel.topAnchor.constraint(equalTo: titleLabel.bottomAnchor, constant: 8),
            detailLabel.leadingAnchor.constraint(equalTo: titleLabel.leadingAnchor),
            detailLabel.trailingAnchor.constraint(equalTo: titleLabel.trailingAnchor),
            openButton.topAnchor.constraint(equalTo: detailLabel.bottomAnchor, constant: 20),
            openButton.leadingAnchor.constraint(equalTo: titleLabel.leadingAnchor)
        ])
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        LexLog.log("viewDidAppear didStart=\(didStart)")
        guard !didStart else { return }
        didStart = true
        Task { await handoff() }
    }

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        LexLog.log("viewWillDisappear didFinish=\(didFinish)")
    }

    @objc private func openTapped() {
        Task { await openAndFinish() }
    }

    private func handoff() async {
        LexLog.log("handoff started, extensionContext=\(extensionContext == nil ? "nil" : "present")")
        let text = await SharedTextLoader.load(from: extensionContext)
        if let text {
            LexLog.log("loaded shared text, \(text.count) chars")
            SharedCapture.save(text)
        } else {
            LexLog.log("no shared text loaded")
        }
        pendingURL = SharedCapture.makeOpenURL(text: text)
        LexLog.log("open url \(Self.describe(pendingURL))")
        await openAndFinish()
    }

    private func openAndFinish() async {
        LexLog.log("openAndFinish \(Self.describe(pendingURL))")
        let opened = await openHost(pendingURL)
        LexLog.log("openAndFinish result opened=\(opened) didFinish=\(didFinish)")
        if opened {
            finishOpen()
        } else if !didFinish {
            showManualOpen()
        }
    }

    private func finishOpen() {
        guard !didFinish else {
            LexLog.log("finishOpen ignored, already finished")
            return
        }
        didFinish = true
        LexLog.log("open succeeded, dismissing share sheet")
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { [weak self] in
            LexLog.log("completeRequest")
            self?.extensionContext?.completeRequest(returningItems: nil)
        }
    }

    private func showManualOpen() {
        guard !didFinish else { return }
        LexLog.log("showing Open Lex button")
        detailLabel.text = "Lex has this passage. Open it to choose the word."
        openButton.isHidden = false
    }

    private func openHost(_ url: URL) async -> Bool {
        LexLog.log("trying UIApplication.open")
        if await openViaApplication(url) {
            return true
        }
        LexLog.log("UIApplication.open did not open Lex, trying extensionContext.open")
        return await openViaExtensionContext(url)
    }

    private func openViaExtensionContext(_ url: URL) async -> Bool {
        guard let context = extensionContext else {
            LexLog.log("no extensionContext")
            return false
        }
        return await withCheckedContinuation { continuation in
            let box = ResumeOnce(continuation)
            LexLog.log("extensionContext.open started")
            context.open(url) { success in
                LexLog.log("extensionContext.open callback success=\(success)")
                box.resume(success)
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 4) {
                LexLog.log("extensionContext.open timed out")
                box.resume(false)
            }
        }
    }

    /// `extensionContext.open` returns false from a share extension. UIKit also rejects the deprecated `openURL:`.
    /// Walk to UIApplication specifically. `_UIHostedWindowScene` implements the same selector with a different options type, and calling it crashes.
    private func openViaApplication(_ url: URL) async -> Bool {
        let selector = NSSelectorFromString("openURL:options:completionHandler:")
        var responder: UIResponder? = self
        var chain: [String] = []
        while let current = responder {
            let name = String(describing: type(of: current))
            chain.append(name)
            if name == "UIApplication" {
                guard current.responds(to: selector) else {
                    LexLog.log("UIApplication missing modern open, chain \(chain.joined(separator: " → "))")
                    return false
                }
                LexLog.log("calling UIApplication.open chain \(chain.joined(separator: " → "))")
                return await invokeOpen(current, selector: selector, url: url)
            }
            responder = current.next
        }
        LexLog.log("UIApplication not found, chain \(chain.joined(separator: " → "))")
        return false
    }

    private func invokeOpen(_ target: UIResponder, selector: Selector, url: URL) async -> Bool {
        await withCheckedContinuation { continuation in
            let box = ResumeOnce(continuation)
            let completion: @convention(block) (Bool) -> Void = { success in
                LexLog.log("UIApplication.open completion success=\(success)")
                box.resume(success)
            }
            let implementation = target.method(for: selector)
            typealias OpenFunction = @convention(c) (
                AnyObject,
                Selector,
                NSURL,
                NSDictionary,
                @convention(block) (Bool) -> Void
            ) -> Void
            let function = unsafeBitCast(implementation, to: OpenFunction.self)
            function(target, selector, url as NSURL, NSDictionary(), completion)
            DispatchQueue.main.asyncAfter(deadline: .now() + 4) {
                LexLog.log("UIApplication.open timed out")
                box.resume(false)
            }
        }
    }

    private static func describe(_ url: URL) -> String {
        let count = URLComponents(url: url, resolvingAgainstBaseURL: false)?
            .queryItems?
            .first { $0.name == "text" }?
            .value?
            .count ?? 0
        return "\(url.scheme ?? "")://\(url.host ?? "") textChars=\(count)"
    }
}

private final class ResumeOnce: @unchecked Sendable {
    private var continuation: CheckedContinuation<Bool, Never>?
    private let lock = NSLock()

    init(_ continuation: CheckedContinuation<Bool, Never>) {
        self.continuation = continuation
    }

    func resume(_ value: Bool) {
        lock.lock()
        let continuation = continuation
        self.continuation = nil
        lock.unlock()
        continuation?.resume(returning: value)
    }
}

private enum SharedTextLoader {
    static func load(from context: NSExtensionContext?) async -> String? {
        let items = context?.inputItems as? [NSExtensionItem] ?? []
        let providers = items.flatMap { $0.attachments ?? [] }
        let types = providers.map { $0.registeredTypeIdentifiers.joined(separator: ",") }
        LexLog.log("input items=\(items.count) attachments=\(providers.count) types=[\(types.joined(separator: " | "))]")
        let textTypes = [UTType.plainText, .utf8PlainText, .text]
        for type in textTypes {
            for provider in providers where provider.hasItemConformingToTypeIdentifier(type.identifier) {
                if let text = await loadString(from: provider, type: type) {
                    return text
                }
            }
        }
        for provider in providers where provider.hasItemConformingToTypeIdentifier(UTType.url.identifier) {
            if let url = await loadURL(from: provider) {
                return url.absoluteString
            }
        }
        return nil
    }

    private static func loadString(from provider: NSItemProvider, type: UTType) async -> String? {
        let item = await loadItem(from: provider, type: type)
        let text: String?
        if let string = item as? String {
            text = string
        } else if let attributed = item as? NSAttributedString {
            text = attributed.string
        } else if let data = item as? Data {
            text = String(data: data, encoding: .utf8)
        } else {
            text = nil
        }
        let trimmed = text?.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let trimmed, !trimmed.isEmpty else { return nil }
        return trimmed
    }

    private static func loadURL(from provider: NSItemProvider) async -> URL? {
        let item = await loadItem(from: provider, type: .url)
        if let url = item as? URL { return url }
        if let string = item as? String { return URL(string: string) }
        return nil
    }

    private static func loadItem(from provider: NSItemProvider, type: UTType) async -> NSSecureCoding? {
        await withCheckedContinuation { (continuation: CheckedContinuation<NSSecureCoding?, Never>) in
            let box = ItemResume(continuation)
            provider.loadItem(forTypeIdentifier: type.identifier, options: nil) { item, error in
                if let error {
                    LexLog.log("loadItem \(type.identifier) error \(error.localizedDescription)")
                } else {
                    LexLog.log("loadItem \(type.identifier) item=\(item.map { String(describing: Swift.type(of: $0)) } ?? "nil")")
                }
                box.resume(item as? NSSecureCoding)
            }
            DispatchQueue.global().asyncAfter(deadline: .now() + 3) {
                box.resume(nil)
            }
        }
    }
}

private final class ItemResume: @unchecked Sendable {
    private var continuation: CheckedContinuation<NSSecureCoding?, Never>?
    private let lock = NSLock()

    init(_ continuation: CheckedContinuation<NSSecureCoding?, Never>) {
        self.continuation = continuation
    }

    func resume(_ value: NSSecureCoding?) {
        lock.lock()
        let continuation = continuation
        self.continuation = nil
        lock.unlock()
        continuation?.resume(returning: value)
    }
}
