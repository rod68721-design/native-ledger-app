import SwiftUI
import PhotosUI

struct AddEntryView: View {
    @State var ledger: LedgerKind
    @State private var isIncome = false
    @State private var title = ""
    @State private var amount = ""
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Form {
                Picker("帳本", selection: $ledger) {
                    ForEach(LedgerKind.allCases) { kind in
                        Text(kind.rawValue).tag(kind)
                    }
                }
                .pickerStyle(.segmented)

                Picker("類型", selection: $isIncome) {
                    Text("支出").tag(false)
                    Text("收入").tag(true)
                }
                .pickerStyle(.segmented)

                TextField("標題", text: $title)
                TextField("金額（台幣）", text: $amount)
                    .keyboardType(.decimalPad)

                Text("最小驗證版：按下儲存只關閉表單，尚未寫入後端。")
                    .font(.caption).foregroundStyle(.secondary)
            }
            .navigationTitle("記一筆")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("儲存") { dismiss() }
                }
            }
        }
    }
}

/// 拍照記帳：真機開相機；模擬器或無相機時退相簿選圖。
struct CameraEntryView: View {
    var ledger: LedgerKind
    @State private var image: UIImage?
    @State private var pickerItem: PhotosPickerItem?
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            VStack(spacing: 16) {
                if let image {
                    Image(uiImage: image)
                        .resizable().scaledToFit()
                        .frame(maxHeight: 360)
                        .clipShape(RoundedRectangle(cornerRadius: 12))
                    Text("已取得照片。OCR 辨識與登錄待後端定案後接上。")
                        .font(.caption).foregroundStyle(.secondary)
                } else if UIImagePickerController.isSourceTypeAvailable(.camera) {
                    CameraPicker(image: $image)
                        .ignoresSafeArea()
                } else {
                    Text("此裝置無相機，請從相簿選收據照片")
                        .foregroundStyle(.secondary)
                    PhotosPicker(selection: $pickerItem, matching: .images) {
                        Label("從相簿選擇", systemImage: "photo.on.rectangle")
                    }
                    .buttonStyle(.borderedProminent)
                }
            }
            .padding()
            .navigationTitle("拍照記帳（\(ledger.rawValue)）")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("關閉") { dismiss() }
                }
            }
            .onChange(of: pickerItem) { _, item in
                Task {
                    if let data = try? await item?.loadTransferable(type: Data.self),
                       let uiImage = UIImage(data: data) {
                        image = uiImage
                    }
                }
            }
        }
    }
}

struct CameraPicker: UIViewControllerRepresentable {
    @Binding var image: UIImage?
    @Environment(\.dismiss) private var dismiss

    func makeUIViewController(context: Context) -> UIImagePickerController {
        let picker = UIImagePickerController()
        picker.sourceType = .camera
        picker.delegate = context.coordinator
        return picker
    }

    func updateUIViewController(_ uiViewController: UIImagePickerController, context: Context) {}

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    final class Coordinator: NSObject, UIImagePickerControllerDelegate, UINavigationControllerDelegate {
        let parent: CameraPicker
        init(_ parent: CameraPicker) { self.parent = parent }

        func imagePickerController(_ picker: UIImagePickerController,
                                   didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]) {
            parent.image = info[.originalImage] as? UIImage
        }

        func imagePickerControllerDidCancel(_ picker: UIImagePickerController) {
            parent.dismiss()
        }
    }
}
