//
//  PDFReportOptionsView.swift
//  RentalTracker
//
//  Allows selecting the report filter (Complete Rental History, Current Lease,
//  Previous Lease, Transactions Only, or Custom Date Range) before previewing,
//  saving to iPhone Files, sharing, or printing the generated PDF.
//

import SwiftUI
import UniformTypeIdentifiers
import UIKit

struct PDFReportOptionsView: View {
    @StateObject private var viewModel: PDFReportViewModel
    @Environment(\.dismiss) private var dismiss

    init(property: Property, tenant: TenantRecord) {
        _viewModel = StateObject(wrappedValue: PDFReportViewModel(property: property, tenant: tenant))
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    headerCard
                    filterSection
                    summaryCard
                    actionSection
                }
                .padding(.horizontal, Theme.screenPadding)
                .padding(.vertical, 12)
            }
            .background(AppBackground())
            .navigationTitle("Download Tenant Report")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button("Close") { dismiss() }
                }
            }
            .sheet(isPresented: $viewModel.showingPreview) {
                if let generated = viewModel.generatedPDF {
                    PDFPreviewView(generatedPDF: generated)
                }
            }
            .sheet(isPresented: $viewModel.showingShareSheet) {
                if let generated = viewModel.generatedPDF {
                    PDFActivityViewController(activityItems: [generated.fileURL])
                }
            }
            .fileExporter(
                isPresented: $viewModel.showingFileExporter,
                document: viewModel.exportDocument(),
                contentType: .pdf,
                defaultFilename: viewModel.generatedPDF?.fileName ?? viewModel.expectedFileName
            ) { result in
                viewModel.handleFileExportResult(result)
            }
            .alert("Report Error", isPresented: Binding(
                get: { viewModel.errorMessage != nil },
                set: { if !$0 { viewModel.errorMessage = nil } }
            )) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(viewModel.errorMessage ?? "")
            }
        }
    }

    private var headerCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                VStack(alignment: .leading, spacing: 3) {
                    Text(viewModel.tenant.fullName)
                        .font(.title3.weight(.bold))
                    Text("\(viewModel.property.name)  ·  \(viewModel.property.category.rawValue)")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Text(viewModel.tenant.statusTag)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(viewModel.tenant.isCurrent ? Color(red: 0.13, green: 0.68, blue: 0.42) : Color.secondary)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(
                        (viewModel.tenant.isCurrent ? Color(red: 0.13, green: 0.68, blue: 0.42) : Color.secondary).opacity(0.14),
                        in: Capsule()
                    )
            }

            Divider()

            HStack {
                Label("Output file:", systemImage: "doc.richtext.fill")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Text(viewModel.expectedFileName)
                    .font(.caption.weight(.semibold))
                    .lineLimit(1)
                    .truncationMode(.middle)
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .cardStyle()
    }

    private var filterSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            ReportSectionHeader(
                title: "Report Scope",
                subtitle: "Choose what records to include in the PDF statement",
                symbolName: "line.3.horizontal.decrease.circle.fill"
            )

            ForEach(viewModel.availableFilterTypes) { option in
                Button {
                    Haptics.selection()
                    viewModel.filterType = option
                } label: {
                    HStack(spacing: 12) {
                        Image(systemName: viewModel.filterType == option ? "checkmark.circle.fill" : "circle")
                            .font(.title3)
                            .foregroundStyle(viewModel.filterType == option ? Theme.primary : .secondary)

                        VStack(alignment: .leading, spacing: 2) {
                            Text(option.rawValue)
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(.primary)
                            Text(subtitle(for: option))
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }

                        Spacer()
                    }
                    .padding(12)
                    .background(
                        viewModel.filterType == option ? Theme.primary.opacity(0.08) : Color(.tertiarySystemGroupedBackground),
                        in: RoundedRectangle(cornerRadius: 12, style: .continuous)
                    )
                }
                .buttonStyle(.plain)
            }

            if viewModel.filterType == .customDateRange {
                VStack(spacing: 10) {
                    DatePicker(
                        "From Date",
                        selection: $viewModel.customStartDate,
                        displayedComponents: .date
                    )
                    .font(.subheadline.weight(.medium))

                    DatePicker(
                        "To Date",
                        selection: $viewModel.customEndDate,
                        displayedComponents: .date
                    )
                    .font(.subheadline.weight(.medium))
                }
                .padding(12)
                .background(Color(.tertiarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .cardStyle()
    }

    private var summaryCard: some View {
        let report = viewModel.previewReportSummary
        return VStack(alignment: .leading, spacing: 12) {
            ReportSectionHeader(
                title: "Included Database Records",
                subtitle: "Verified figures at report generation",
                symbolName: "checkmark.shield.fill"
            )

            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 10) {
                SummaryMiniMetric(
                    title: "Rent Collected",
                    value: CurrencyFormatter.string(from: report.monthlyRentTotals.totalRentCollected),
                    tint: Color(red: 0.10, green: 0.56, blue: 0.34)
                )
                SummaryMiniMetric(
                    title: "Overdue & Pending",
                    value: CurrencyFormatter.string(from: report.overduePendingSummary.totalOutstandingRent),
                    tint: report.overduePendingSummary.totalOverdueRent > 0 ? Color.red : Theme.primary
                )
                SummaryMiniMetric(
                    title: "Advance Balance",
                    value: CurrencyFormatter.string(from: report.advanceRent.remainingBalance),
                    tint: Color(red: 0.14, green: 0.27, blue: 0.49)
                )
                SummaryMiniMetric(
                    title: "Transactions",
                    value: "\(report.transactions.count) entries",
                    tint: Theme.secondary
                )
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .cardStyle()
    }

    private var actionSection: some View {
        VStack(spacing: 10) {
            if let message = viewModel.saveSuccessMessage {
                HStack(spacing: 8) {
                    Image(systemName: "checkmark.circle.fill")
                        .foregroundStyle(.green)
                    Text(message)
                        .font(.caption.weight(.medium))
                    Spacer()
                }
                .padding(12)
                .background(Color.green.opacity(0.12), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            }

            Button {
                Haptics.selection()
                viewModel.generatePDF(openPreviewAfterGeneration: true)
            } label: {
                HStack {
                    if viewModel.isGenerating {
                        ProgressView().tint(.white)
                    } else {
                        Image(systemName: "doc.text.magnifyingglass")
                    }
                    Text("Preview PDF Report")
                }
            }
            .buttonStyle(PrimaryButtonStyle())
            .disabled(viewModel.isGenerating)

            HStack(spacing: 10) {
                Button {
                    Haptics.selection()
                    if viewModel.generatePDF(openPreviewAfterGeneration: false) != nil {
                        viewModel.showingFileExporter = true
                    }
                } label: {
                    Label("Save to Files", systemImage: "folder.badge.plus")
                        .font(.subheadline.weight(.semibold))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 12)
                }
                .buttonStyle(.borderedProminent)
                .tint(Color(red: 0.08, green: 0.16, blue: 0.31))

                Button {
                    Haptics.selection()
                    if viewModel.generatePDF(openPreviewAfterGeneration: false) != nil {
                        viewModel.showingShareSheet = true
                    }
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
                    if let pdf = viewModel.generatePDF(openPreviewAfterGeneration: false) {
                        printGeneratedPDF(pdf)
                    }
                } label: {
                    Label("Print", systemImage: "printer")
                        .font(.subheadline.weight(.semibold))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 12)
                }
                .buttonStyle(.bordered)
                .tint(.secondary)
            }
        }
    }

    private func subtitle(for option: ReportFilterType) -> String {
        switch option {
        case .completeHistory:
            return "All leases, advance rent, security deposit, monthly rent schedule & transactions"
        case .currentLease:
            return "Active or notice-period lease details, monthly rent & transactions"
        case .previousLease:
            return "Completed or past lease records and final settlement details"
        case .transactionsOnly:
            return "Summary & complete chronological transaction ledger only"
        case .customDateRange:
            return "Filter monthly rent & transactions between selected dates"
        }
    }

    private func printGeneratedPDF(_ pdf: GeneratedPDFReport) {
        guard UIPrintInteractionController.canPrint(pdf.data) else {
            viewModel.errorMessage = "Printing is not supported on this device or simulator."
            return
        }
        let controller = UIPrintInteractionController.shared
        let info = UIPrintInfo(dictionary: nil)
        info.outputType = .general
        info.jobName = pdf.fileName
        controller.printInfo = info
        controller.printingItem = pdf.data
        controller.present(animated: true)
    }
}

private struct SummaryMiniMetric: View {
    let title: String
    let value: String
    let tint: Color

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(.caption2.weight(.medium))
                .foregroundStyle(.secondary)
            Text(value)
                .font(.subheadline.weight(.bold))
                .foregroundStyle(tint)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(.tertiarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
    }
}
