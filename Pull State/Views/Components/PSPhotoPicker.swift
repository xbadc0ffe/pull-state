import SwiftUI
import PhotosUI
import UIKit

/// Wraps a button label with an action sheet offering Photos + (when available)
/// Camera. Every pick or capture is prepared off the main thread
/// (`PSPhotoCrop.sourceImage`) and then cropped in `PSPhotoCropSheet`, so
/// the stored photo is always a square JPEG; nothing else is ever written to
/// `data`. While a photo loads (an iCloud original can take a while) the
/// label shows a spinner; a photo that can't be loaded or cropped gets a
/// plain alert.
struct PSPhotoSourceMenu<Label: View>: View {
    @Binding var data: Data?
    @ViewBuilder var label: () -> Label

    @Environment(\.psPalette) private var palette
    @Environment(\.psTempUnit) private var tempUnit
    @State private var showSheet = false
    @State private var pickerItem: PhotosPickerItem? = nil
    @State private var showPhotos = false
    @State private var showCamera = false
    @State private var pendingCrop: PendingCropImage? = nil
    @State private var loading = false
    @State private var showFailure = false

    private var cameraAvailable: Bool {
        UIImagePickerController.isSourceTypeAvailable(.camera)
    }

    var body: some View {
        Button {
            if cameraAvailable {
                showSheet = true
            } else {
                showPhotos = true
            }
        } label: {
            label()
                .opacity(loading ? 0.35 : 1)
                .overlay {
                    if loading {
                        ProgressView()
                            .controlSize(.small)
                            .tint(palette.ink)
                    }
                }
        }
        .buttonStyle(.plain)
        .disabled(loading)
        .accessibilityValue(loading ? "Loading photo" : "")
        .confirmationDialog("Add Photo", isPresented: $showSheet, titleVisibility: .hidden) {
            Button("Take Photo") { showCamera = true }
            Button("Choose from Photos") { showPhotos = true }
            Button("Cancel", role: .cancel) {}
        }
        .photosPicker(isPresented: $showPhotos, selection: $pickerItem, matching: .images, photoLibrary: .shared())
        .onChange(of: pickerItem) { _, newItem in
            guard let newItem else { return }
            loading = true
            Task {
                // A failed load (an iCloud original offline, say) is reported
                // like an unreadable photo.
                let bytes = try? await newItem.loadTransferable(type: Data.self)
                let image: UIImage? = if let bytes {
                    await Task.detached(priority: .userInitiated) { PSPhotoCrop.sourceImage(from: bytes) }.value
                } else {
                    nil
                }
                pickerItem = nil
                prepared(image)
            }
        }
        .fullScreenCover(isPresented: $showCamera) {
            CameraImagePicker { captured in
                guard let captured else { return }
                loading = true
                Task {
                    let image = await Task.detached(priority: .userInitiated) {
                        PSPhotoCrop.sourceImage(from: captured)
                    }.value
                    prepared(image)
                }
            }
            .ignoresSafeArea()
            .environment(\.psPalette, palette)
            .environment(\.psTempUnit, tempUnit)
        }
        .fullScreenCover(item: $pendingCrop) { wrap in
            PSPhotoCropSheet(
                sourceImage: wrap.image,
                onCommit: { croppedData in
                    data = croppedData
                    pendingCrop = nil
                },
                onFailure: {
                    pendingCrop = nil
                    reportFailure()
                },
                onCancel: { pendingCrop = nil }
            )
            .environment(\.psPalette, palette)
            .environment(\.psTempUnit, tempUnit)
        }
        // On its own view, so it can't hide the dialog above.
        .background {
            Color.clear
                .alert("Couldn't load this photo", isPresented: $showFailure) {
                    Button("OK", role: .cancel) {}
                } message: {
                    Text("Try again, or pick another photo. A photo kept in iCloud needs a connection to download.")
                }
        }
    }

    /// Opens the crop screen on a prepared photo, or reports one that
    /// couldn't be loaded.
    private func prepared(_ image: UIImage?) {
        loading = false
        if let image {
            pendingCrop = PendingCropImage(image: image)
        } else {
            reportFailure()
        }
    }

    /// Shows the alert once the picker or crop screen has finished closing;
    /// presenting at once can be dropped.
    private func reportFailure() {
        Task {
            try? await Task.sleep(for: EntrySaver.alertSpacing)
            showFailure = true
        }
    }
}

/// Identifiable wrapper so the crop sheet can be presented via
/// `.fullScreenCover(item:)`, which dismisses cleanly when set back to nil.
private struct PendingCropImage: Identifiable {
    let id = UUID()
    let image: UIImage
}

/// The camera, for `PSPhotoSourceMenu`'s Take Photo. UIKit because SwiftUI
/// has no camera capture view; `UIImagePickerController` is wrapped in the
/// smallest representable that hands back the captured `UIImage` (or nil on
/// cancel), so the camera and Photos paths share the same crop step.
private struct CameraImagePicker: UIViewControllerRepresentable {
    let onCapture: (UIImage?) -> Void
    @Environment(\.dismiss) private var dismiss

    func makeUIViewController(context: Context) -> UIImagePickerController {
        let c = UIImagePickerController()
        c.sourceType = .camera
        c.allowsEditing = false
        c.delegate = context.coordinator
        return c
    }

    func updateUIViewController(_ uiViewController: UIImagePickerController, context: Context) {}

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    /// The picker's delegate: closes the camera, then hands back the
    /// capture (nil on cancel).
    final class Coordinator: NSObject, UINavigationControllerDelegate, UIImagePickerControllerDelegate {
        let parent: CameraImagePicker
        init(_ parent: CameraImagePicker) { self.parent = parent }

        func imagePickerController(_ picker: UIImagePickerController,
                                   didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]) {
            let image = info[.originalImage] as? UIImage
            parent.dismiss()
            // Defer the callback so the camera fullScreenCover finishes
            // dismissing before the crop sheet is presented — otherwise
            // SwiftUI may swallow the new presentation.
            DispatchQueue.main.async {
                self.parent.onCapture(image)
            }
        }

        func imagePickerControllerDidCancel(_ picker: UIImagePickerController) {
            parent.dismiss()
            DispatchQueue.main.async {
                self.parent.onCapture(nil)
            }
        }
    }
}
