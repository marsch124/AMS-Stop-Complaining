import SwiftUI
import PhotosUI
import ImageIO
import UniformTypeIdentifiers
import StopCore

// Photos: one JPEG per photo in the Photos folder next to the shared file, so they travel through iCloud too.
// Each photo is made smaller first (longest side 2048 points, good quality), so a year of evenings stays small.
// A photo not yet fetched from iCloud shows a soft placeholder and appears by itself once it is there.

@MainActor
enum PhotoFiles {
    static var folder: URL?
    static let keepRemovedFiles = true

    static func url(_ file: String) -> URL? { folder?.appendingPathComponent(file) }

    /// Saves a picture and returns its file name; nil (with the reason) when it could not be written.
    static func save(_ image: UIImage) -> Result<String, PhotoError> {
        guard let folder else { return .failure(.noFolder) }
        guard let jpeg = smaller(image, longest: 2048).jpegData(compressionQuality: 0.82) else { return .failure(.notAPicture) }
        let name = "p_" + UUID().uuidString.prefix(12).lowercased() + ".jpg"
        let url = folder.appendingPathComponent(name)
        // A new file under a name of its own: written plainly. (0.1 asked iCloud's coordinator first, on the
        // screen's thread — one more place the app could stand still.)
        do { try jpeg.write(to: url, options: .atomic) } catch { return .failure(.write(error.localizedDescription)) }
        ThumbCache.shared.removeAll()
        return .success(name)
    }

    /// Removes these files — photos this device just took off a record or never saved — unless a record still
    /// points at them. Only named files: a photo another device added is never removed because its record has not
    /// arrived here yet.
    static func discard(_ files: [String], _ data: StopData) {
        // 0.1 keeps every file: removing one at once could take a photo from another device's newer change or
        // from a safety copy put back later. A removed photo is no longer shown; its file stays in the folder.
        guard keepRemovedFiles == false, let folder else { return }
        for f in Rules.unusedPhotos(files: files.filter { !$0.isEmpty }, data) {
            NSFileCoordinator().coordinate(writingItemAt: folder.appendingPathComponent(f), options: .forDeleting, error: nil) { u in
                try? FileManager.default.removeItem(at: u)
            }
        }
    }

    /// The picture made smaller for showing (thumbnails and the viewer), or nil when the file is not on this device yet.
    nonisolated static func load(_ url: URL, longest: CGFloat) -> UIImage? {
        if url.path.contains("Mobile Documents") {
            let status = (try? url.resourceValues(forKeys: [.ubiquitousItemDownloadingStatusKey]))?.ubiquitousItemDownloadingStatus
            if status != nil && status != .current && !FileManager.default.fileExists(atPath: url.path) {
                try? FileManager.default.startDownloadingUbiquitousItem(at: url)
                return nil
            }
        }
        guard let src = CGImageSourceCreateWithURL(url as CFURL, nil) else {
            try? FileManager.default.startDownloadingUbiquitousItem(at: url)
            return nil
        }
        let opts: [CFString: Any] = [kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceCreateThumbnailWithTransform: true,
                                     kCGImageSourceThumbnailMaxPixelSize: longest]
        return CGImageSourceCreateThumbnailAtIndex(src, 0, opts as CFDictionary).map { UIImage(cgImage: $0) }
    }

    static func smaller(_ image: UIImage, longest: CGFloat) -> UIImage {
        let s = image.size
        let scale = min(1, longest / max(s.width, s.height, 1))
        guard scale < 1 else { return image }
        let size = CGSize(width: (s.width * scale).rounded(), height: (s.height * scale).rounded())
        let f = UIGraphicsImageRendererFormat.default(); f.scale = 1
        return UIGraphicsImageRenderer(size: size, format: f).image { _ in image.draw(in: CGRect(origin: .zero, size: size)) }
    }
}

enum PhotoError: Error {
    case noFolder, notAPicture, write(String)
    var text: String {
        switch self {
        case .noFolder: "The photo folder is not there. Try again in a moment."
        case .notAPicture: "That photo could not be read."
        case .write(let why): "The photo could not be saved: \(why)"
        }
    }
}

final class ThumbCache: @unchecked Sendable {
    static let shared = ThumbCache()
    private let cache = NSCache<NSString, UIImage>()
    func get(_ key: String) -> UIImage? { cache.object(forKey: key as NSString) }
    func set(_ key: String, _ img: UIImage) { cache.setObject(img, forKey: key as NSString) }
    func removeAll() { cache.removeAllObjects() }
}

/// A square photo. Tries again every 2 seconds while iCloud is still fetching it (up to a minute).
struct PhotoThumb: View {
    let file: String
    var size: CGFloat = 64
    @State private var image: UIImage?
    @State private var missing = false
    @Environment(\.colorScheme) private var scheme
    @EnvironmentObject private var store: Store

    var body: some View {
        ZStack {
            if let image {
                Image(uiImage: image).resizable().scaledToFill()
            } else {
                Theme.wash(Theme.photos, scheme)
                Image(systemName: missing ? "photo.badge.exclamationmark" : "icloud.and.arrow.down")
                    .font(.system(size: size * 0.3)).foregroundStyle(Theme.ink(Theme.photos, scheme))
            }
        }
        .frame(width: size, height: size)
        .clipShape(RoundedRectangle(cornerRadius: size * 0.18, style: .continuous))
        .accessibilityLabel(image == nil ? (missing ? "Photo not found" : "Photo, still coming from iCloud") : "Photo")
        // The photo folder is known a moment after the start: fetch again then.
        .task(id: file + "|" + (store.photosURL?.path ?? "")) { await fetch() }
    }

    private func fetch() async {
        let key = "\(file)@\(Int(size))"
        if let c = ThumbCache.shared.get(key) { image = c; return }
        guard let url = store.photosURL?.appendingPathComponent(file) else { return }
        let px = size * 3
        for _ in 0..<30 {
            if let img = await Task.detached(priority: .userInitiated, operation: { PhotoFiles.load(url, longest: px) }).value {
                ThumbCache.shared.set(key, img); image = img; return
            }
            try? await Task.sleep(nanoseconds: 2_000_000_000)
            if Task.isCancelled { return }
        }
        missing = true
    }
}

/// One photo as big as the screen. Done closes it.
struct PhotoViewer: View {
    let item: Rules.PhotoItem
    @State private var image: UIImage?
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var store: Store

    var body: some View { sheetBody.countsAsSheet() }

    @ViewBuilder private var sheetBody: some View {
        NavigationStack {
            VStack(spacing: 10) {
                if let image {
                    Image(uiImage: image).resizable().scaledToFit().clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                } else {
                    ProgressView("Fetching the photo from iCloud…").frame(maxHeight: .infinity)
                }
                if !item.caption.isEmpty {
                    Text(item.caption).font(.body).frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            .padding(Theme.edge)
            .navigationTitle(dayTitle(item.day))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() }.accessibilityIdentifier("photo-done") } }
            .task(id: store.photosURL) {
                guard let url = store.photosURL?.appendingPathComponent(item.file) else { return }
                for _ in 0..<30 {
                    if let img = await Task.detached(operation: { PhotoFiles.load(url, longest: 2400) }).value { image = img; return }
                    try? await Task.sleep(nanoseconds: 2_000_000_000)
                }
            }
        }
        .accessibilityIdentifier("photo-viewer")
    }
}

/// "Monday 14 December"
func dayTitle(_ day: String) -> String {
    guard let d = Day.date(day) else { return day }
    return d.formatted(.dateTime.weekday(.wide).day().month(.wide))
}

/// "Add a photo": from the library (no question asked by the iPhone) or the camera.
struct AddPhotoButtons: View {
    var limit: Int
    var added: (UIImage) -> Void
    @State private var picks: [PhotosPickerItem] = []
    @State private var camera = false

    var body: some View {
        HStack(spacing: Theme.gap) {
            PhotosPicker(selection: $picks, maxSelectionCount: max(1, limit), matching: .images) {
                Label("Choose photo", systemImage: "photo.on.rectangle")
            }
            .buttonStyle(TintButtonStyle(colour: Theme.photos))
            .accessibilityIdentifier("photo-library")
            if UIImagePickerController.isSourceTypeAvailable(.camera) {
                Button { camera = true } label: { Label("Take photo", systemImage: "camera.fill") }
                    .buttonStyle(TintButtonStyle(colour: Theme.photos))
                    .accessibilityIdentifier("photo-camera")
            }
        }
        .disabled(limit <= 0)
        .onChange(of: picks) { _, items in
            guard !items.isEmpty else { return }
            Task {
                for item in items.prefix(limit) {
                    if let data = try? await item.loadTransferable(type: Data.self), let img = UIImage(data: data) { added(img) }
                }
                picks = []
            }
        }
        .fullScreenCover(isPresented: $camera) { CameraView { added($0) }.ignoresSafeArea() }
    }
}

/// The iPhone's own camera screen.
struct CameraView: UIViewControllerRepresentable {
    var took: (UIImage) -> Void
    @Environment(\.dismiss) private var dismiss
    func makeUIViewController(context: Context) -> UIImagePickerController {
        let p = UIImagePickerController()
        p.sourceType = .camera
        p.delegate = context.coordinator
        return p
    }
    func updateUIViewController(_ vc: UIImagePickerController, context: Context) {}
    func makeCoordinator() -> Coordinator { Coordinator(self) }
    final class Coordinator: NSObject, UIImagePickerControllerDelegate, UINavigationControllerDelegate {
        let parent: CameraView
        init(_ p: CameraView) { parent = p }
        func imagePickerController(_ picker: UIImagePickerController, didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]) {
            if let img = info[.originalImage] as? UIImage { parent.took(img) }
            parent.dismiss()
        }
        func imagePickerControllerDidCancel(_ picker: UIImagePickerController) { parent.dismiss() }
    }
}

/// Invented photos for the demo and the pictures: soft colour fields with a simple symbol, drawn on the spot.
enum DemoPhotos {
    @MainActor static func write(to folder: URL) -> [String] {
        let looks: [(String, UIColor, UIColor)] = [
            ("sailboat.fill", .systemBlue, .systemIndigo),
            ("sun.horizon.fill", .systemOrange, .systemPink),
            ("cup.and.saucer.fill", .brown, .systemOrange),
            ("key.fill", .systemPurple, .systemIndigo),
        ]
        var out: [String] = []
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        for (i, l) in looks.enumerated() {
            let size = CGSize(width: 900, height: 900)
            let img = UIGraphicsImageRenderer(size: size).image { ctx in
                let colours = [l.1.withAlphaComponent(0.85).cgColor, l.2.withAlphaComponent(0.55).cgColor]
                let g = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colours as CFArray, locations: [0, 1])!
                ctx.cgContext.drawLinearGradient(g, start: .zero, end: CGPoint(x: size.width, y: size.height), options: [])
                let cfg = UIImage.SymbolConfiguration(pointSize: 330, weight: .regular)
                if let sym = UIImage(systemName: l.0, withConfiguration: cfg)?.withTintColor(.white.withAlphaComponent(0.92), renderingMode: .alwaysOriginal) {
                    sym.draw(in: CGRect(x: (size.width - sym.size.width) / 2, y: (size.height - sym.size.height) / 2, width: sym.size.width, height: sym.size.height))
                }
            }
            let name = "p_demo\(i).jpg"
            if let d = img.jpegData(compressionQuality: 0.8), (try? d.write(to: folder.appendingPathComponent(name))) != nil { out.append(name) }
        }
        return out
    }
}
