import CoreGraphics
import Foundation
import Observation
import SwiftUI
import AppKit
import UniformTypeIdentifiers

@MainActor
@Observable
final class RedactionImageModel: RedactionCanvasModel {
    @ObservationIgnored let sourceURL: URL
    @ObservationIgnored let baseImage: CGImage
    @ObservationIgnored private let redactor: ImageRedactor
    @ObservationIgnored private let detector: ImageTextDetector
    @ObservationIgnored private let autoDetect: Bool

    var rects: [RedactionRect]
    var maskStyle: ImageMaskStyle = .black
    var exportFormat: ImageExportFormat = .png
    var selectedRectId: UUID?
    var hoveredRectId: UUID?
    var renderedImage: CGImage?
    var isScanning = false
    var isSaving = false
    var statusMessage: String?

    private var undoStack: [[RedactionRect]] = []
    @ObservationIgnored private var nextManualNumber = 1
    @ObservationIgnored private var renderTask: Task<Void, Never>?
    @ObservationIgnored private var scanTask: Task<Void, Never>?
    @ObservationIgnored private var hasScanned = false

    private static let maxUndoDepth = 30

    init(
        sourceURL: URL,
        baseImage: CGImage,
        initialRects: [RedactionRect] = [],
        redactor: ImageRedactor,
        detector: ImageTextDetector = ImageTextDetector(),
        autoDetect: Bool = true
    ) {
        self.sourceURL = sourceURL
        self.baseImage = baseImage
        self.rects = initialRects
        self.redactor = redactor
        self.detector = detector
        self.autoDetect = autoDetect
    }

    var activeCount: Int {
        rects.filter(\.isEnabled).count
    }

    var allEnabled: Bool {
        !rects.isEmpty && activeCount == rects.count
    }

    var canUndo: Bool {
        !undoStack.isEmpty
    }

    var selectedRect: RedactionRect? {
        guard let selectedRectId else { return nil }
        return rects.first { $0.id == selectedRectId }
    }

    var subtitle: String {
        let base = "Скрыто областей: \(activeCount) из \(rects.count) · \(baseImage.width)×\(baseImage.height)"
        return isScanning ? "Поиск данных (OCR)… · \(base)" : base
    }

    func displayedImage(showOriginal: Bool) -> CGImage {
        showOriginal ? baseImage : (renderedImage ?? baseImage)
    }

    func start() {
        rerender()
        startAutoDetectIfNeeded()
    }

    func stop() {
        renderTask?.cancel()
        scanTask?.cancel()
    }

    func selectRect(at normalizedPoint: CGPoint) {
        selectedRectId = rects
            .filter { $0.normalizedRect.contains(normalizedPoint) }
            .min { lhs, rhs in
                (lhs.normalizedRect.width * lhs.normalizedRect.height)
                    < (rhs.normalizedRect.width * rhs.normalizedRect.height)
            }?
            .id
    }

    func addRect(_ normalizedRect: CGRect) {
        let pixelWidth = normalizedRect.width * CGFloat(baseImage.width)
        let pixelHeight = normalizedRect.height * CGFloat(baseImage.height)
        guard pixelWidth >= 2, pixelHeight >= 2 else { return }

        recordUndoSnapshot()
        let item = RedactionRect(
            normalizedRect: normalizedRect,
            label: "Область \(nextManualNumber)",
            category: .manual,
            isManual: true
        )
        nextManualNumber += 1
        rects.append(item)
        selectedRectId = item.id
        statusMessage = nil
        rerender()
    }

    func updateRect(id: UUID, to normalizedRect: CGRect) {
        let pixelWidth = normalizedRect.width * CGFloat(baseImage.width)
        let pixelHeight = normalizedRect.height * CGFloat(baseImage.height)
        guard pixelWidth >= 2, pixelHeight >= 2,
              let index = rects.firstIndex(where: { $0.id == id }),
              rects[index].normalizedRect != normalizedRect else { return }

        recordUndoSnapshot()
        rects[index].normalizedRect = normalizedRect
        rerender()
    }

    func isEnabledBinding(for id: UUID) -> Binding<Bool> {
        Binding(
            get: { [weak self] in
                self?.rects.first(where: { $0.id == id })?.isEnabled ?? false
            },
            set: { [weak self] newValue in
                self?.setRectEnabled(id: id, isEnabled: newValue)
            }
        )
    }

    func setRectEnabled(id: UUID, isEnabled: Bool) {
        guard let index = rects.firstIndex(where: { $0.id == id }),
              rects[index].isEnabled != isEnabled else { return }
        recordUndoSnapshot()
        rects[index].isEnabled = isEnabled
        rerender()
    }

    func toggleRect(id: UUID) {
        guard let index = rects.firstIndex(where: { $0.id == id }) else { return }
        recordUndoSnapshot()
        rects[index].isEnabled.toggle()
        rerender()
    }

    func toggleAll() {
        guard !rects.isEmpty else { return }
        recordUndoSnapshot()
        let nextState = !allEnabled
        for index in rects.indices {
            rects[index].isEnabled = nextState
        }
        rerender()
    }

    func deleteRect(id: UUID) {
        guard let index = rects.firstIndex(where: { $0.id == id }) else { return }
        recordUndoSnapshot()
        rects.remove(at: index)
        if selectedRectId == id { selectedRectId = nil }
        if hoveredRectId == id { hoveredRectId = nil }
        rerender()
    }

    func deleteSelected() {
        guard let selectedRectId else { return }
        deleteRect(id: selectedRectId)
    }

    func undo() {
        guard let previous = undoStack.popLast() else { return }
        rects = previous
        if let selected = selectedRectId, !rects.contains(where: { $0.id == selected }) {
            selectedRectId = nil
        }
        if let hovered = hoveredRectId, !rects.contains(where: { $0.id == hovered }) {
            hoveredRectId = nil
        }
        rerender()
    }

    func rerender() {
        renderTask?.cancel()
        let currentRects = rects
        let currentStyle = maskStyle
        let base = baseImage
        let redactor = self.redactor

        renderTask = Task { @MainActor [weak self] in
            let result = await Task.detached(priority: .userInitiated) {
                redactor.render(baseImage: base, rects: currentRects, style: currentStyle)
            }.value
            guard !Task.isCancelled else { return }
            self?.renderedImage = result
        }
    }

    func saveImage() {
        isSaving = true
        let currentRects = rects
        let currentStyle = maskStyle
        let base = baseImage
        let redactor = self.redactor
        let sourceURL = self.sourceURL
        let format = exportFormat

        Task { @MainActor in
            defer { isSaving = false }

            let data = await Task.detached(priority: .userInitiated) { () -> Data? in
                guard let finalImage = redactor.render(
                    baseImage: base,
                    rects: currentRects,
                    style: currentStyle
                ) else {
                    return nil
                }
                return redactor.exportData(from: finalImage, format: format)
            }.value

            guard let data else {
                statusMessage = "Не удалось подготовить \(format.title)"
                return
            }

            guard let url = await FileSaveDialog.pickURL(
                suggestedFrom: sourceURL,
                fileExtension: format.fileExtension,
                contentType: format.utType
            ) else {
                return
            }

            do {
                try data.write(to: url, options: .atomic)
                statusMessage = "Сохранено (без EXIF): \(url.lastPathComponent)"
            } catch {
                statusMessage = error.localizedDescription
            }
        }
    }
    
    func copyImage() {
        guard let rendered = redactor.render(
            baseImage: baseImage,
            rects: rects,
            style: maskStyle
        ), let pngData = redactor.exportData(from: rendered, format: .png) else {
            statusMessage = "Не удалось скопировать изображение"
            return
        }

        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        if pasteboard.setData(pngData, forType: .png) {
            statusMessage = "Скопировано в буфер (без EXIF)"
        } else {
            statusMessage = "Не удалось записать изображение в буфер"
        }
    }
    
    private func recordUndoSnapshot() {
        undoStack.append(rects)
        if undoStack.count > Self.maxUndoDepth {
            undoStack.removeFirst()
        }
    }

    private func startAutoDetectIfNeeded() {
        guard autoDetect, !hasScanned else { return }
        hasScanned = true
        isScanning = true

        let base = baseImage
        let detector = self.detector

        scanTask?.cancel()
        scanTask = Task { @MainActor [weak self] in
            let result = await Task.detached(priority: .userInitiated) {
                Result { try detector.detect(in: base) }
            }.value
            guard !Task.isCancelled, let self else { return }

            self.isScanning = false
            switch result {
            case .success(let detected):
                if detected.isEmpty {
                    if self.rects.isEmpty {
                        self.statusMessage = "Автоматически ничего не найдено"
                    }
                } else {
                    self.rects.insert(contentsOf: detected, at: 0)
                    self.statusMessage = "Найдено автоматически: \(detected.count)"
                    self.rerender()
                }
            case .failure(let error):
                self.statusMessage = "Ошибка OCR: \(error.localizedDescription)"
            }
        }
    }
}
