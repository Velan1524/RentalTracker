//
//  PDFReportViewModel.swift
//  RentalTracker
//
//  Handles report filtering options, live summary counts, offline PDF generation,
//  and presentation of preview, share sheet, Save to Files, and Print actions.
//

import Foundation
import UniformTypeIdentifiers
import SwiftUI

struct PDFTransferDocument: FileDocument {
    static var readableContentTypes: [UTType] { [.pdf] }

    let data: Data

    init(data: Data) {
        self.data = data
    }

    init(configuration: ReadConfiguration) throws {
        self.data = configuration.file.regularFileContents ?? Data()
    }

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: data)
    }
}

@MainActor
final class PDFReportViewModel: ObservableObject {
    @Published var filterType: ReportFilterType = .completeHistory
    @Published var customStartDate: Date
    @Published var customEndDate: Date = Date()

    @Published private(set) var isGenerating = false
    @Published var generatedPDF: GeneratedPDFReport?
    @Published var errorMessage: String?

    @Published var showingPreview = false
    @Published var showingShareSheet = false
    @Published var showingFileExporter = false
    @Published var saveSuccessMessage: String?

    let property: Property
    let tenant: TenantRecord

    init(property: Property, tenant: TenantRecord) {
        self.property = property
        self.tenant = tenant

        let earliestLeaseStart = tenant.leases.map(\.startDate).min()
            ?? Calendar.current.date(byAdding: .year, value: -1, to: Date())
            ?? Date()
        self.customStartDate = earliestLeaseStart
    }

    var availableFilterTypes: [ReportFilterType] {
        ReportFilterType.allCases.filter { filter in
            if filter == .previousLease {
                return tenant.leases.contains(where: { $0.status == .completed || $0.status == .terminated || $0.status == .renewed })
            }
            if filter == .currentLease {
                return tenant.leases.contains(where: { $0.status == .active || $0.status == .noticePeriod })
            }
            return true
        }
    }

    var filterConfiguration: ReportFilterConfiguration {
        ReportFilterConfiguration(
            filterType: filterType,
            startDate: min(customStartDate, customEndDate),
            endDate: max(customStartDate, customEndDate)
        )
    }

    var previewReportSummary: TenantFinancialReport {
        TenantReportService.generateReport(
            property: property,
            tenant: tenant,
            filter: filterConfiguration
        )
    }

    var expectedFileName: String {
        PDFFormatter.fileName(
            propertyName: property.name,
            tenantName: tenant.fullName,
            reportType: filterType.fileToken
        )
    }

    @discardableResult
    func generatePDF(openPreviewAfterGeneration: Bool = true) -> GeneratedPDFReport? {
        isGenerating = true
        errorMessage = nil

        let report = TenantReportService.generateReport(
            property: property,
            tenant: tenant,
            filter: filterConfiguration
        )

        do {
            let result = try PDFReportService.generatePDF(for: report)
            generatedPDF = result
            isGenerating = false
            if openPreviewAfterGeneration {
                showingPreview = true
            }
            return result
        } catch {
            errorMessage = error.localizedDescription
            isGenerating = false
            return nil
        }
    }

    func exportDocument() -> PDFTransferDocument? {
        guard let data = generatedPDF?.data else { return nil }
        return PDFTransferDocument(data: data)
    }

    func handleFileExportResult(_ result: Result<URL, Error>) {
        switch result {
        case .success(let url):
            saveSuccessMessage = "Saved to Files as \(url.lastPathComponent)"
        case .failure(let error):
            errorMessage = "Could not save file: \(error.localizedDescription)"
        }
    }
}
