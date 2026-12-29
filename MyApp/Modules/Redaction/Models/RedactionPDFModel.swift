import CoreGraphics
import Foundation
import Observation
import PDFKit
import SwiftUI
import UniformTypeIdentifiers

@MainActor
@Observable
final class RedactionPDFModel {
    @ObservationIgnored let sourceURL: URL
    @ObservationIgnored private let document: PDFDocument
    @ObservationIgnored private let pdfRedactor: PDFRedactor
    @ObservationIgnored private let imageRedactor: ImageRedactor

    var currentPageIndex = 0
    let pageCount: Int
    var maskStyle: ImageMaskStyle = .black
    var selectedRectId: UUID?
    var hoveredRectId: UUID?
    var currentPageImage: CGImage?
    var renderedImage: CGImage?
    var isScanningAll = false
    var scannedPagesCount = 0
    var isSaving = false
    var statusMessage: String?

    var rectsByPage: [Int: [RedactionRect]] = [:]
    var sourceByPage: [Int: PDFDetectionSource] = [:]

    private struct UndoEntry {
        let pageIndex: Int
        let rects: [RedactionRect]
    }

    private var undoStack: [UndoEntry] = []
    @ObservationIgnored private var scannedPages: Set<Int> = []
    @ObservationIgnored private var pageImageCache: [Int: CGImage] = [:]
    @ObservationIgnored private var cacheOrder: [Int] = []
    @ObservationIgnored private var nextManualNumberByPage: [Int: Int] = [:]
    @ObservationIgnored private var renderTask: Task<Void, Never>?
    @ObservationIgnored private var scanAllTask: Task<Void, Never>?
    @ObservationIgnored private var loadPageTask: Task<Void, Never>?
    @ObservationIgnored private var hasStarted = false

    private static let maxUndoDepth = 30
    private static let maxCachedPages = 6

    init(
        sourceURL: URL,
        document: PDFDocument,
        pdfRedactor: PDFRedactor,
        imageRedactor: ImageRedactor
    ) {
        self.sourceURL = sourceURL
        self.document = document
        self.pageCount = document.pageCount
        self.pdfRedactor = pdfRedactor
        self.imageRedactor = imageRedactor
    }

    var currentRects: [RedactionRect] {
        rectsByPage[currentPageIndex] ?? []
    }

    var currentSource: PDFDetectionSource? {
        sourceByPage[currentPageIndex]
    }

    var activeOnPageCount: Int {
        currentRects.filter(\.isEnabled).count
    }

    var totalActiveCount: Int {
        rectsByPage.values.reduce(0) { $0 + $1.filter(\.isEnabled).count }
    }

    var allEnabledOnPage: Bool {
        !currentRects.isEmpty && activeOnPageCount == currentRects.count
    }

    var canUndo: Bool {
        !undoStack.isEmpty
    }

    var canGoPrevious: Bool {
        currentPageIndex > 0
    }

    var canGoNext: Bool {
        currentPageIndex + 1 < pageCount
    }

    var subtitle: String {
        let pageInfo = "Стр. \(currentPageIndex + 1)/\(pageCount) · На стр.: \(activeOnPageCount)/\(currentRects.count) · Всего скрыто: \(totalActiveCount)"
        if isScanningAll {
            return "Анализ \(scannedPagesCount)/\(pageCount)… · \(pageInfo)"
        }
        return pageInfo
    }

    /// Lightweight adapter allowing `RedactionImageCanvas` to drive the currently displayed PDF page.
    var currentPageCanvasModel: PDFPageCanvasAdapter? {
        guard let currentPageImage else { return nil }
        return PDFPageCanvasAdapter(parent: self, baseImage: currentPageImage)
    }

    // MARK: - Lifecycle & Navigation

    func start() {
        guard !hasStarted else { return }
        hasStarted = true
        loadCurrentPage()
        scanRemainingPagesInBackground()
    }

    func stop() {
        renderTask?.cancel()
        scanAllTask?.cancel()
        loadPageTask?.cancel()
    }

    func goToPreviousPage() {
        guard canGoPrevious else { return }
        goToPage(currentPageIndex - 1)
    }

    func goToNextPage() {
        guard canGoNext else { return }
        goToPage(currentPageIndex + 1)
    }

    func goToPage(_ index: Int) {
        guard (0..<pageCount).contains(index), index != currentPageIndex else { return }
        currentPageIndex = index
        selectedRectId = nil
        hoveredRectId = nil
        loadCurrentPage()
    }

    // MARK: - Mutations & Undo

    func selectRect(at normalizedPoint: CGPoint) {
        selectedRectId = currentRects
            .filter { $0.normalizedRect.contains(normalizedPoint) }
            .min { lhs, rhs in
                (lhs.normalizedRect.width * lhs.normalizedRect.height)
                    < (rhs.normalizedRect.width * rhs.normalizedRect.height)
            }?
            .id
    }

    func addRect(_ normalizedRect: CGRect) {
        guard let currentPageImage else { return }
        let pixelWidth = normalizedRect.width * CGFloat(currentPageImage.width)
        let pixelHeight = normalizedRect.height * CGFloat(currentPageImage.height)
        guard pixelWidth >= 2, pixelHeight >= 2 else { return }

        let pageIndex = currentPageIndex
        recordUndoSnapshot(for: pageIndex)

        let number = nextManualNumberByPage[pageIndex] ?? 1
        nextManualNumberByPage[pageIndex] = number + 1

        let item = RedactionRect(
            normalizedRect: normalizedRect,
            label: "Область \(number)",
            category: .manual,
            isManual: true
        )
        var list = rectsByPage[pageIndex] ?? []
        list.append(item)
        rectsByPage[pageIndex] = list
        selectedRectId = item.id
        statusMessage = nil
        rerender()
    }

    func updateRect(id: UUID, to normalizedRect: CGRect) {
        guard let currentPageImage else { return }
        let pixelWidth = normalizedRect.width * CGFloat(currentPageImage.width)
        let pixelHeight = normalizedRect.height * CGFloat(currentPageImage.height)
        let pageIndex = currentPageIndex
        guard pixelWidth >= 2, pixelHeight >= 2,
              var list = rectsByPage[pageIndex],
              let index = list.firstIndex(where: { $0.id == id }),
              list[index].normalizedRect != normalizedRect else { return }

        recordUndoSnapshot(for: pageIndex)
        list[index].normalizedRect = normalizedRect
        rectsByPage[pageIndex] = list
        rerender()
    }

    func isEnabledBinding(for id: UUID) -> Binding<Bool> {
        Binding(
            get: { [weak self] in
                self?.currentRects.first(where: { $0.id == id })?.isEnabled ?? false
            },
            set: { [weak self] newValue in
                self?.setRectEnabled(id: id, isEnabled: newValue)
            }
        )
    }

    func setRectEnabled(id: UUID, isEnabled: Bool) {
        let pageIndex = currentPageIndex
        guard var list = rectsByPage[pageIndex],
              let index = list.firstIndex(where: { $0.id == id }),
              list[index].isEnabled != isEnabled else { return }
        recordUndoSnapshot(for: pageIndex)
        list[index].isEnabled = isEnabled
        rectsByPage[pageIndex] = list
        rerender()
    }

    func toggleRect(id: UUID) {
        let pageIndex = currentPageIndex
        guard var list = rectsByPage[pageIndex],
              let index = list.firstIndex(where: { $0.id == id }) else { return }
        recordUndoSnapshot(for: pageIndex)
        list[index].isEnabled.toggle()
        rectsByPage[pageIndex] = list
        rerender()
    }
    func toggleAllOnPage() {
        let pageIndex = currentPageIndex
        guard var list = rectsByPage[pageIndex], !list.isEmpty else { return }
        recordUndoSnapshot(for: pageIndex)
        let nextState = !allEnabledOnPage
        for index in list.indices {
            list[index].isEnabled = nextState
        }
        rectsByPage[pageIndex] = list
        rerender()
    }

    func deleteRect(id: UUID) {
        let pageIndex = currentPageIndex
        guard var list = rectsByPage[pageIndex],
              let index = list.firstIndex(where: { $0.id == id }) else { return }
        recordUndoSnapshot(for: pageIndex)
        list.remove(at: index)
        rectsByPage[pageIndex] = list
        if selectedRectId == id { selectedRectId = nil }
        if hoveredRectId == id { hoveredRectId = nil }
        rerender()
    }

    func deleteSelected() {
        guard let selectedRectId else { return }
        deleteRect(id: selectedRectId)
    }

    func undo() {
        guard let entry = undoStack.popLast() else { return }
        rectsByPage[entry.pageIndex] = entry.rects
        if entry.pageIndex == currentPageIndex {
            if let selected = selectedRectId, !entry.rects.contains(where: { $0.id == selected }) {
                selectedRectId = nil
            }
            if let hovered = hoveredRectId, !entry.rects.contains(where: { $0.id == hovered }) {
                hoveredRectId = nil
            }
            rerender()
        } else {
            goToPage(entry.pageIndex)
        }
    }

    // MARK: - Rendering, Scanning & Export

    func rerender() {
        renderTask?.cancel()
        guard let base = currentPageImage else {
            renderedImage = nil
            return
        }
        let rects = currentRects
        let style = maskStyle
        let redactor = imageRedactor

        renderTask = Task { @MainActor [weak self] in
            let result = await Task.detached(priority: .userInitiated) {
                redactor.render(baseImage: base, rects: rects, style: style)
            }.value
            guard !Task.isCancelled else { return }
            self?.renderedImage = result
        }
    }

    func savePDF() {
        isSaving = true
        let document = self.document
        let pdfRedactor = self.pdfRedactor
        let style = self.maskStyle
        let sourceURL = self.sourceURL

        Task { @MainActor [weak self] in
            guard let self else { return }
            defer { self.isSaving = false }

            // Ensure every page has been analyzed before exporting so no unviewed page leaks secrets.
            let unscanned = (0..<self.pageCount).filter { !self.scannedPages.contains($0) }
            if !unscanned.isEmpty {
                self.statusMessage = "Проверяем оставшиеся страницы…"
                for pageIndex in unscanned {
                    let analysis = await self.analyzePage(at: pageIndex)
                    guard let analysis else { continue }
                    self.applyScanResult(analysis, for: pageIndex)
                }
            }

            let rectsSnapshot = self.rectsByPage
            let data = await Task.detached(priority: .userInitiated) {
                pdfRedactor.exportRedactedPDF(
                    document: document,
                    rectsByPage: rectsSnapshot,
                    style: style
                )
            }.value

            guard let data else {
                self.statusMessage = "Не удалось подготовить PDF"
                return
            }

            guard let url = await FileSaveDialog.pickURL(
                suggestedFrom: sourceURL,
                fileExtension: "pdf",
                contentType: .pdf
            ) else {
                return
            }

            do {
                try data.write(to: url, options: .atomic)
                self.statusMessage = "Сохранено: \(url.lastPathComponent)"
            } catch {
                self.statusMessage = error.localizedDescription
            }
        }
    }

    // MARK: - Private

    private func loadCurrentPage() {
        loadPageTask?.cancel()
        let pageIndex = currentPageIndex

        if let cached = pageImageCache[pageIndex] {
            currentPageImage = cached
            renderedImage = cached
            rerender()
            return
        }

        currentPageImage = nil
        renderedImage = nil
        let document = self.document
        let pdfRedactor = self.pdfRedactor

        loadPageTask = Task { @MainActor [weak self] in
            let image = await Task.detached(priority: .userInitiated) { () -> CGImage? in
                guard let page = document.page(at: pageIndex) else { return nil }
                return pdfRedactor.renderPage(page)
            }.value
            guard !Task.isCancelled, let self, self.currentPageIndex == pageIndex else { return }

            if let image {
                self.cacheImage(image, for: pageIndex)
                self.currentPageImage = image
                self.renderedImage = image
                self.rerender()
            } else {
                self.statusMessage = "Не удалось отрисовать страницу \(pageIndex + 1)"
            }
        }
    }

    private func scanRemainingPagesInBackground() {
        scanAllTask?.cancel()
        isScanningAll = true

        scanAllTask = Task { @MainActor [weak self] in
            guard let self else { return }
            defer { self.isScanningAll = false }

            for pageIndex in 0..<self.pageCount {
                guard !Task.isCancelled else { return }
                if self.scannedPages.contains(pageIndex) { continue }

                guard let analysis = await self.analyzePage(at: pageIndex) else { continue }
                guard !Task.isCancelled else { return }
                self.applyScanResult(analysis, for: pageIndex)
            }

            let total = self.totalActiveCount
            if total == 0 {
                self.statusMessage = "Автоматически ничего не найдено"
            } else {
                self.statusMessage = "Проверено стр.: \(self.pageCount) · найдено: \(total)"
            }
        }
    }

    private func analyzePage(at pageIndex: Int) async -> PDFPageAnalysis? {
        let document = self.document
        let pdfRedactor = self.pdfRedactor
        let cachedImage = self.pageImageCache[pageIndex]

        return await Task.detached(priority: .userInitiated) {
            guard let page = document.page(at: pageIndex) else { return nil }
            guard let image = cachedImage ?? pdfRedactor.renderPage(page) else { return nil }
            return try? pdfRedactor.detectSensitiveRegions(on: page, renderedImage: image)
        }.value
    }

    private func applyScanResult(_ analysis: PDFPageAnalysis, for pageIndex: Int) {
        scannedPages.insert(pageIndex)
        scannedPagesCount = scannedPages.count
        sourceByPage[pageIndex] = analysis.source

        if !analysis.rects.isEmpty {
            var existing = rectsByPage[pageIndex] ?? []
            existing.insert(contentsOf: analysis.rects, at: 0)
            rectsByPage[pageIndex] = existing
            if pageIndex == currentPageIndex {
                rerender()
            }
        }
    }

    private func cacheImage(_ image: CGImage, for pageIndex: Int) {
        pageImageCache[pageIndex] = image
        cacheOrder.removeAll { $0 == pageIndex }
        cacheOrder.append(pageIndex)
        if cacheOrder.count > Self.maxCachedPages, let evicted = cacheOrder.first {
            cacheOrder.removeFirst()
            pageImageCache.removeValue(forKey: evicted)
        }
    }

    private func recordUndoSnapshot(for pageIndex: Int) {
        undoStack.append(UndoEntry(pageIndex: pageIndex, rects: rectsByPage[pageIndex] ?? []))
        if undoStack.count > Self.maxUndoDepth {
            undoStack.removeFirst()
        }
    }
}

@MainActor
final class PDFPageCanvasAdapter: RedactionCanvasModel {
    private let parent: RedactionPDFModel
    let baseImage: CGImage

    init(parent: RedactionPDFModel, baseImage: CGImage) {
        self.parent = parent
        self.baseImage = baseImage
    }

    var rects: [RedactionRect] { parent.currentRects }
    var selectedRectId: UUID? { parent.selectedRectId }
    var hoveredRectId: UUID? { parent.hoveredRectId }
    var selectedRect: RedactionRect? {
        guard let id = parent.selectedRectId else { return nil }
        return parent.currentRects.first { $0.id == id }
    }

    func displayedImage(showOriginal: Bool) -> CGImage {
        showOriginal ? baseImage : (parent.renderedImage ?? baseImage)
    }

    func selectRect(at normalizedPoint: CGPoint) { parent.selectRect(at: normalizedPoint) }
    func addRect(_ normalizedRect: CGRect) { parent.addRect(normalizedRect) }
    func updateRect(id: UUID, to normalizedRect: CGRect) { parent.updateRect(id: id, to: normalizedRect) }
    func toggleRect(id: UUID) { parent.toggleRect(id: id) }
    func deleteSelected() { parent.deleteSelected() }
}
