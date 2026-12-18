//
//  PDFPreviewView.swift
//  RentalTracker
//
//  Native PDFKit document preview with Download/Save to Files, Share Sheet, and AirPrint.
//

import SwiftUI
import PDFKit
import UniformTypeIdentifiers
import UIKit

struct PDFPreviewView: View {
    let generatedPDF: GeneratedPDFReport
    @Environment(\.dismiss) private var dismiss

    @State private var showingShareSheet = false
    @State private var showingFileExporter = false
    @State private var statusBanner: String?
    @State private var errorMessage: String?

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                if let statusBanner {
                    HStack(spacing: 8) {
                        Image(systemName: "checkmark.circle.fill")
                            .foregroundStyle(.green)
                        Text(statusBanner)
                            .font(.caption.weight(.medium))
                        Spacer()
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 10)
                    .background(Color.green.opacity(0.12))
                }

                PDFKitDocumentView(data: generatedPDF.data)
                    .ignoresSafeArea(edges: .horizontal)

                actionBar
            }
            .navigationTitle("PDF Report Preview")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button("Done") { dismiss() }
                }
                ToolbarItem(placement: .navigationBarTrailing) {
                    Text("\(generatedPDF.pageCount) \(generatedPDF.pageCount == 1 ? "page" : "pages")")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                }
            }
            .sheet(isPresented: $showingShareSheet) {
                PDFActivityViewController(activityItems: [generatedPDF.fileURL])
            }
            .fileExporter(
                isPresented: $showingFileExporter,
                document: PDFTransferDocument(data: generatedPDF.data),
                contentType: .pdf,
                defaultFilename: generatedPDF.fileName
            ) { result in
                switch result {
                case .success(let url):
                    Haptics.success()
                    statusBanner = "Saved to Files: \(url.lastPathComponent)"
                case .failure(let error):
                    errorMessage = "Save failed: \(error.localizedDescription)"
                }
            }
            .alert("Unable to Complete Action", isPresented: Binding(
                get: { errorMessage != nil },
                set: { if !$0 { errorMessage = nil } }
            )) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(errorMessage ?? "")
            }
        }
    }

    private var actionBar: some View {
        VStack(spacing: 10) {
            Text(generatedPDF.fileName)
                .font(.caption2.weight(.medium))
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .truncationMode(.middle)

            HStack(spacing: 10) {
                Button {
                    Haptics.selection()
                    showingFileExporter = true
                } label: {
                    Label("Save PDF", systemImage: "arrow.down.doc.fill")
                        .font(.subheadline.weight(.semibold))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 12)
                }
                .buttonStyle(.borderedProminent)
                .tint(Color(red: 0.08, green: 0.16, blue: 0.31))

                Button {
                    Haptics.selection()
                    showingShareSheet = true
                } label: {
                    Label("Share", systemImage: "square.and.arrow.up")
                        .font(.subheadline.weight(.semibold))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 12)
                }
                .buttonStyle(.bordered)
                .tint(Theme.primary)

                Button {
                    Haptics.selection()
                    printPDF()
                } label: {
                    Label("Print", systemImage: "printer.fill")
                        .font(.subheadline.weight(.semibold))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 12)
                }
                .buttonStyle(.bordered)
                .tint(.secondary)
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .background(.ultraThinMaterial)
    }

    private func printPDF() {
        guard UIPrintInteractionController.canPrint(generatedPDF.data) else {
            errorMessage = "Printing is not supported on this device or simulator."
            return
        }
        let printController = UIPrintInteractionController.shared
        let printInfo = UIPrintInfo(dictionary: nil)
        printInfo.outputType = .general
        printInfo.jobName = generatedPDF.fileName
        printController.printInfo = printInfo
        printController.printingItem = generatedPDF.data
        printController.present(animated: true)
    }
}

// MARK: - UIKit Representables

struct PDFKitDocumentView: UIViewRepresentable {
    let data: Data

    func makeUIView(context: Context) -> PDFView {
        let pdfView = PDFView()
        pdfView.autoScales = true
        pdfView.displayMode = .singlePageContinuous
        pdfView.displayDirection = .vertical
        pdfView.backgroundColor = UIColor.systemGroupedBackground
        pdfView.document = PDFDocument(data: data)
        return pdfView
    }

    func updateUIView(_ uiView: PDFView, context: Context) {
        if uiView.document == nil {
            uiView.document = PDFDocument(data: data)
        }
    }
}

struct PDFActivityViewController: UIViewControllerRepresentable {
    let activityItems: [Any]

    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: activityItems, applicationActivities: nil)
    }

    func updateUIViewController(_ uiViewController: UIActivityViewController, context: Context) {}
}
