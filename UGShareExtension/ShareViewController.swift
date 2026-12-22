import UIKit
import UniformTypeIdentifiers

final class ShareViewController: UIViewController {
    private static let appGroupIdentifier = "group.com.organizationName.UG.shared"
    private static let pendingItemsKey = "ug.pendingShares.v1"

    private let statusLabel = UILabel()
    private let saveButton = UIButton(type: .system)

    override func viewDidLoad() {
        super.viewDidLoad()
        configureView()
    }

    private func configureView() {
        view.backgroundColor = UIColor(red: 0.035, green: 0.035, blue: 0.045, alpha: 1)

        let titleLabel = UILabel()
        titleLabel.text = "Open in UG"
        titleLabel.font = .systemFont(ofSize: 22, weight: .bold)
        titleLabel.textColor = .white
        titleLabel.textAlignment = .center

        statusLabel.text = "Save a link or file to open next time you use UG."
        statusLabel.font = .systemFont(ofSize: 15, weight: .regular)
        statusLabel.textColor = UIColor.white.withAlphaComponent(0.65)
        statusLabel.textAlignment = .center
        statusLabel.numberOfLines = 0

        saveButton.setTitle("Save to UG", for: .normal)
        saveButton.titleLabel?.font = .systemFont(ofSize: 17, weight: .semibold)
        saveButton.setTitleColor(.white, for: .normal)
        saveButton.backgroundColor = UIColor(red: 1, green: 0.13, blue: 0.19, alpha: 1)
        saveButton.layer.cornerRadius = 16
        saveButton.addTarget(self, action: #selector(saveSharedItem), for: .touchUpInside)

        let stack = UIStackView(arrangedSubviews: [titleLabel, statusLabel, saveButton])
        stack.axis = .vertical
        stack.spacing = 18
        stack.alignment = .fill
        stack.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(stack)

        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 24),
            stack.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -24),
            stack.centerYAnchor.constraint(equalTo: view.centerYAnchor),
            saveButton.heightAnchor.constraint(equalToConstant: 52)
        ])
    }

    @objc private func saveSharedItem() {
        guard let provider = (extensionContext?.inputItems as? [NSExtensionItem])?
            .flatMap({ $0.attachments ?? [] })
            .first else {
            finish(success: false, message: "No link or file was received.")
            return
        }

        saveButton.isEnabled = false
        statusLabel.text = "Preparing your item…"

        if provider.hasItemConformingToTypeIdentifier(UTType.fileURL.identifier) {
            saveFile(from: provider, typeIdentifier: UTType.fileURL.identifier)
            return
        }

        if provider.hasItemConformingToTypeIdentifier(UTType.url.identifier) {
            provider.loadItem(forTypeIdentifier: UTType.url.identifier, options: nil) { [weak self] item, error in
                guard let self, error == nil, let value = Self.stringValue(from: item) else {
                    self?.finish(success: false, message: "UG couldn’t read that link.")
                    return
                }
                self.enqueue(["kind": "url", "value": value])
            }
            return
        }

        let fileTypes = [UTType.image, .movie, .pdf, .audio, .data]
        if let type = fileTypes.first(where: { provider.hasItemConformingToTypeIdentifier($0.identifier) }) {
            saveFile(from: provider, typeIdentifier: type.identifier)
            return
        }

        if provider.hasItemConformingToTypeIdentifier(UTType.plainText.identifier) {
            provider.loadItem(forTypeIdentifier: UTType.plainText.identifier, options: nil) { [weak self] item, error in
                guard let self, error == nil, let value = Self.stringValue(from: item) else {
                    self?.finish(success: false, message: "UG couldn’t read that text.")
                    return
                }
                self.enqueue(["kind": "text", "value": value])
            }
            return
        }

        finish(success: false, message: "This item type isn’t supported yet.")
    }

    private func saveFile(from provider: NSItemProvider, typeIdentifier: String) {
        provider.loadFileRepresentation(forTypeIdentifier: typeIdentifier) { [weak self] temporaryURL, error in
            guard let self, error == nil, let temporaryURL,
                  let container = FileManager.default.containerURL(
                    forSecurityApplicationGroupIdentifier: Self.appGroupIdentifier
                  ) else {
                self?.finish(success: false, message: "UG couldn’t access that file.")
                return
            }

            let incomingFolder = container.appendingPathComponent("Incoming", isDirectory: true)
            do {
                try FileManager.default.createDirectory(
                    at: incomingFolder,
                    withIntermediateDirectories: true
                )
                let fileName = temporaryURL.lastPathComponent.isEmpty ? "shared-file" : temporaryURL.lastPathComponent
                let fileExtension = temporaryURL.pathExtension
                var destination = incomingFolder.appendingPathComponent(UUID().uuidString)
                if !fileExtension.isEmpty {
                    destination.appendPathExtension(fileExtension)
                }
                try FileManager.default.copyItem(at: temporaryURL, to: destination)
                self.enqueue([
                    "kind": "file",
                    "value": destination.path,
                    "name": fileName
                ])
            } catch {
                self.finish(success: false, message: "UG couldn’t save that file.")
            }
        }
    }

    private func enqueue(_ item: [String: String]) {
        guard let defaults = UserDefaults(suiteName: Self.appGroupIdentifier) else {
            finish(success: false, message: "UG couldn’t save the shared item.")
            return
        }
        var items = defaults.array(forKey: Self.pendingItemsKey) as? [[String: String]] ?? []
        items.append(item)
        defaults.set(items, forKey: Self.pendingItemsKey)
        finish(success: true, message: "Saved. Open UG to view it.")
    }

    private func finish(success: Bool, message: String) {
        DispatchQueue.main.async {
            self.statusLabel.text = message
            self.saveButton.setTitle(success ? "Saved to UG" : "Try Again", for: .normal)
            self.saveButton.isEnabled = !success
            if success {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.7) {
                    self.extensionContext?.completeRequest(returningItems: nil)
                }
            }
        }
    }

    private static func stringValue(from item: NSSecureCoding?) -> String? {
        if let url = item as? URL { return url.absoluteString }
        if let url = item as? NSURL { return url.absoluteString }
        if let text = item as? String { return text }
        if let data = item as? Data { return String(data: data, encoding: .utf8) }
        return nil
    }
}
