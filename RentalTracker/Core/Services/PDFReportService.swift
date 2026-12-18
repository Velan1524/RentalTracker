//
//  PDFReportService.swift
//  RentalTracker
//
//  Offline, native multi-page PDF generator using UIGraphicsPDFRenderer and PDFKit.
//  Renders a print-ready financial statement in a navy blue, white, and light grey theme
//  with automatic page breaks, repeated table headers, Indian Rupee formatting, and
//  exact "Page X of Y" footers.
//

import Foundation
import UIKit
import PDFKit

enum PDFReportError: LocalizedError {
    case writeFailed(Error)
    case emptyDocument

    var errorDescription: String? {
        switch self {
        case .writeFailed(let error):
            return "Unable to save the PDF file: \(error.localizedDescription)"
        case .emptyDocument:
            return "The generated PDF document was empty."
        }
    }
}

struct GeneratedPDFReport: Identifiable, Equatable {
    let id = UUID()
    let fileURL: URL
    let fileName: String
    let data: Data
    let pageCount: Int
    let generatedAt: Date
}

enum PDFReportService {
    private static let pageRect = CGRect(x: 0, y: 0, width: 612, height: 792) // US Letter
    private static let marginX: CGFloat = 34
    private static let marginTop: CGFloat = 34
    private static let footerTopY: CGFloat = 752
    private static let contentBottomY: CGFloat = 738
    private static var contentWidth: CGFloat { pageRect.width - (marginX * 2) }

    // Navy blue, white & light grey palette
    private static let navy = UIColor(red: 0.08, green: 0.16, blue: 0.31, alpha: 1.0)
    private static let navyAccent = UIColor(red: 0.14, green: 0.27, blue: 0.49, alpha: 1.0)
    private static let surfaceGrey = UIColor(red: 0.95, green: 0.96, blue: 0.98, alpha: 1.0)
    private static let rowAltGrey = UIColor(red: 0.975, green: 0.982, blue: 0.992, alpha: 1.0)
    private static let borderGrey = UIColor(red: 0.84, green: 0.87, blue: 0.91, alpha: 1.0)
    private static let textPrimary = UIColor(red: 0.10, green: 0.14, blue: 0.20, alpha: 1.0)
    private static let textSecondary = UIColor(red: 0.36, green: 0.41, blue: 0.49, alpha: 1.0)
    private static let positiveGreen = UIColor(red: 0.10, green: 0.52, blue: 0.31, alpha: 1.0)
    private static let alertRed = UIColor(red: 0.78, green: 0.16, blue: 0.23, alpha: 1.0)
    private static let warningAmber = UIColor(red: 0.82, green: 0.45, blue: 0.05, alpha: 1.0)

    static func generatePDF(for report: TenantFinancialReport) throws -> GeneratedPDFReport {
        let format = UIGraphicsPDFRendererFormat()
        format.documentInfo = [
            kCGPDFContextCreator as String: "Lease Tracker",
            kCGPDFContextTitle as String: "Tenant Rental & Financial History Report",
            kCGPDFContextAuthor as String: "Lease Tracker Property Management"
        ]

        let renderer = UIGraphicsPDFRenderer(bounds: pageRect, format: format)
        let rawData = renderer.pdfData { context in
            let drawer = PDFReportDrawer(context: context, report: report)
            drawer.drawAllSections()
        }

        let finalData = stampPageNumbersAndFooters(on: rawData, report: report)
        guard let pdfDoc = PDFDocument(data: finalData), pdfDoc.pageCount > 0 else {
            throw PDFReportError.emptyDocument
        }

        let fileName = report.suggestedFileName
        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("RentalTrackerReports", isDirectory: true)
        do {
            try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
            let fileURL = tempDir.appendingPathComponent(fileName)
            if FileManager.default.fileExists(atPath: fileURL.path) {
                try FileManager.default.removeItem(at: fileURL)
            }
            try finalData.write(to: fileURL, options: .atomic)
            return GeneratedPDFReport(
                fileURL: fileURL,
                fileName: fileName,
                data: finalData,
                pageCount: pdfDoc.pageCount,
                generatedAt: report.generatedAt
            )
        } catch {
            throw PDFReportError.writeFailed(error)
        }
    }

    // MARK: - Pass 2: Stamp Footers & "Page X of Y"

    private static func stampPageNumbersAndFooters(on rawData: Data, report: TenantFinancialReport) -> Data {
        guard
            let provider = CGDataProvider(data: rawData as CFData),
            let cgPDF = CGPDFDocument(provider),
            cgPDF.numberOfPages > 0
        else {
            return rawData
        }

        let totalPages = cgPDF.numberOfPages
        let renderer = UIGraphicsPDFRenderer(bounds: pageRect)

        return renderer.pdfData { context in
            for pageIndex in 1...totalPages {
                guard let page = cgPDF.page(at: pageIndex) else { continue }
                context.beginPage()
                let cg = context.cgContext

                // Draw original vector page upright inside UIKit flipped coordinates.
                cg.saveGState()
                cg.translateBy(x: 0, y: pageRect.height)
                cg.scaleBy(x: 1, y: -1)
                cg.drawPDFPage(page)
                cg.restoreGState()

                // Separator line
                cg.setStrokeColor(borderGrey.cgColor)
                cg.setLineWidth(0.75)
                cg.move(to: CGPoint(x: marginX, y: footerTopY))
                cg.addLine(to: CGPoint(x: pageRect.width - marginX, y: footerTopY))
                cg.strokePath()

                let footerAttrs: [NSAttributedString.Key: Any] = [
                    .font: UIFont.systemFont(ofSize: 8.0, weight: .regular),
                    .foregroundColor: textSecondary
                ]
                let boldFooterAttrs: [NSAttributedString.Key: Any] = [
                    .font: UIFont.systemFont(ofSize: 8.0, weight: .semibold),
                    .foregroundColor: navy
                ]

                let leftText = "Lease Tracker  ·  Generated \(ReportDateFormatter.timestamp(report.generatedAt))"
                leftText.draw(
                    in: CGRect(x: marginX, y: footerTopY + 7, width: contentWidth * 0.55, height: 14),
                    withAttributes: footerAttrs
                )

                let centerText = "Confidential Financial Statement"
                let centerParagraph = NSMutableParagraphStyle()
                centerParagraph.alignment = .center
                let centerAttrs: [NSAttributedString.Key: Any] = [
                    .font: UIFont.systemFont(ofSize: 7.5, weight: .regular),
                    .foregroundColor: textSecondary,
                    .paragraphStyle: centerParagraph
                ]
                centerText.draw(
                    in: CGRect(x: marginX + contentWidth * 0.45, y: footerTopY + 7, width: contentWidth * 0.30, height: 14),
                    withAttributes: centerAttrs
                )

                let pageText = "Page \(pageIndex) of \(totalPages)"
                let rightParagraph = NSMutableParagraphStyle()
                rightParagraph.alignment = .right
                var pageAttrs = boldFooterAttrs
                pageAttrs[.paragraphStyle] = rightParagraph
                pageText.draw(
                    in: CGRect(x: pageRect.width - marginX - 95, y: footerTopY + 7, width: 95, height: 14),
                    withAttributes: pageAttrs
                )
            }
        }
    }

    // MARK: - Stateful Drawer

    private final class PDFReportDrawer {
        private let context: UIGraphicsPDFRendererContext
        private let report: TenantFinancialReport
        private var cursorY: CGFloat = 0
        private var pageNumber: Int = 0

        init(context: UIGraphicsPDFRendererContext, report: TenantFinancialReport) {
            self.context = context
            self.report = report
        }

        private var cg: CGContext { context.cgContext }

        func drawAllSections() {
            beginNewPage(isFirstPage: true)

            drawHeroBanner()
            drawExecutiveSummaryCards()
            drawTenantAndPropertyCards()
            drawLeaseInformationSection()
            drawAdvanceRentSection()
            drawSecurityDepositSection()
            drawOverduePendingSummarySection()

            if report.includesMonthlyRentSection {
                drawMonthlyRentHistorySection()
            }

            drawTransactionHistorySection()
            drawStatementDisclaimer()
        }

        // MARK: Page Management

        private func beginNewPage(isFirstPage: Bool = false) {
            context.beginPage()
            pageNumber += 1

            // Subtle white background
            cg.setFillColor(UIColor.white.cgColor)
            cg.fill(pageRect)

            if isFirstPage {
                cursorY = marginTop
            } else {
                // Compact continuation header
                let headerRect = CGRect(x: marginX, y: 20, width: contentWidth, height: 22)
                cg.setFillColor(navy.cgColor)
                cg.fill(CGRect(x: 0, y: 0, width: pageRect.width, height: 6))

                let leftAttrs: [NSAttributedString.Key: Any] = [
                    .font: UIFont.systemFont(ofSize: 8.5, weight: .bold),
                    .foregroundColor: navy
                ]
                "TENANT RENTAL & FINANCIAL HISTORY REPORT".draw(
                    in: CGRect(x: headerRect.minX, y: headerRect.minY, width: 300, height: 14),
                    withAttributes: leftAttrs
                )

                let rightStyle = NSMutableParagraphStyle()
                rightStyle.alignment = .right
                let rightAttrs: [NSAttributedString.Key: Any] = [
                    .font: UIFont.systemFont(ofSize: 8.5, weight: .medium),
                    .foregroundColor: textSecondary,
                    .paragraphStyle: rightStyle
                ]
                "\(report.property.name)  ·  \(report.tenant.fullName)".draw(
                    in: CGRect(x: headerRect.minX + 260, y: headerRect.minY, width: contentWidth - 260, height: 14),
                    withAttributes: rightAttrs
                )

                cg.setStrokeColor(borderGrey.cgColor)
                cg.setLineWidth(0.75)
                cg.move(to: CGPoint(x: marginX, y: 38))
                cg.addLine(to: CGPoint(x: pageRect.width - marginX, y: 38))
                cg.strokePath()

                cursorY = 50
            }
        }

        private func ensureSpace(_ requiredHeight: CGFloat, repeatHeader: (() -> Void)? = nil) {
            if cursorY + requiredHeight > contentBottomY {
                beginNewPage()
                repeatHeader?()
            }
        }

        // MARK: 1. Hero Banner

        private func drawHeroBanner() {
            let bannerHeight: CGFloat = 100
            let rect = CGRect(x: marginX, y: cursorY, width: contentWidth, height: bannerHeight)
            drawRoundedRect(rect, radius: 10, fill: navy, stroke: nil)

            // Subtle accent bar on left
            drawRoundedRect(
                CGRect(x: rect.minX, y: rect.minY, width: 6, height: rect.height),
                radius: 3,
                fill: UIColor(red: 0.25, green: 0.62, blue: 0.85, alpha: 1.0),
                stroke: nil
            )

            let brandAttrs: [NSAttributedString.Key: Any] = [
                .font: UIFont.systemFont(ofSize: 9.5, weight: .bold),
                .foregroundColor: UIColor(white: 1.0, alpha: 0.82),
                .kern: 1.4
            ]
            "LEASE TRACKER  ·  PROPERTY FINANCIAL STATEMENT".draw(
                in: CGRect(x: rect.minX + 20, y: rect.minY + 15, width: rect.width - 170, height: 14),
                withAttributes: brandAttrs
            )

            let titleAttrs: [NSAttributedString.Key: Any] = [
                .font: UIFont.systemFont(ofSize: 16.5, weight: .bold),
                .foregroundColor: UIColor.white
            ]
            "TENANT RENTAL & FINANCIAL\nHISTORY REPORT".draw(
                in: CGRect(x: rect.minX + 20, y: rect.minY + 32, width: rect.width - 180, height: 42),
                withAttributes: titleAttrs
            )

            let subAttrs: [NSAttributedString.Key: Any] = [
                .font: UIFont.systemFont(ofSize: 9.5, weight: .medium),
                .foregroundColor: UIColor(white: 1.0, alpha: 0.88)
            ]
            "\(report.property.name)  •  \(report.tenant.fullName) (\(report.tenant.statusTag))".draw(
                in: CGRect(x: rect.minX + 20, y: rect.minY + 76, width: rect.width - 180, height: 14),
                withAttributes: subAttrs
            )

            // Right metadata panel
            let metaStyle = NSMutableParagraphStyle()
            metaStyle.alignment = .right
            let metaLabelAttrs: [NSAttributedString.Key: Any] = [
                .font: UIFont.systemFont(ofSize: 7.5, weight: .semibold),
                .foregroundColor: UIColor(white: 1.0, alpha: 0.65),
                .paragraphStyle: metaStyle
            ]
            let metaValueAttrs: [NSAttributedString.Key: Any] = [
                .font: UIFont.systemFont(ofSize: 9.0, weight: .semibold),
                .foregroundColor: UIColor.white,
                .paragraphStyle: metaStyle
            ]
            let rightX = rect.maxX - 160
            "REPORT TYPE".draw(in: CGRect(x: rightX, y: rect.minY + 18, width: 142, height: 11), withAttributes: metaLabelAttrs)
            report.filter.filterType.rawValue.draw(in: CGRect(x: rightX, y: rect.minY + 30, width: 142, height: 14), withAttributes: metaValueAttrs)

            "GENERATED ON".draw(in: CGRect(x: rightX, y: rect.minY + 50, width: 142, height: 11), withAttributes: metaLabelAttrs)
            ReportDateFormatter.shortDate(report.generatedAt).draw(in: CGRect(x: rightX, y: rect.minY + 62, width: 142, height: 14), withAttributes: metaValueAttrs)

            if report.filter.filterType == .customDateRange {
                let rangeText = "\(ReportDateFormatter.shortDate(report.filter.startDate)) – \(ReportDateFormatter.shortDate(report.filter.endDate))"
                rangeText.draw(in: CGRect(x: rightX - 15, y: rect.minY + 78, width: 157, height: 12), withAttributes: metaLabelAttrs)
            }

            cursorY += bannerHeight + 14
        }

        // MARK: 2. Executive KPI Cards

        private func drawExecutiveSummaryCards() {
            let spacing: CGFloat = 10
            let cardWidth = (contentWidth - (spacing * 3)) / 4
            let cardHeight: CGFloat = 56

            let cards: [(String, String, UIColor, String)] = [
                (
                    "RENT COLLECTED",
                    PDFFormatter.currency(report.monthlyRentTotals.totalRentCollected),
                    positiveGreen,
                    report.includesMonthlyRentSection
                        ? "of \(PDFFormatter.currency(report.monthlyRentTotals.totalRentExpected)) expected"
                        : "Transactions-only view"
                ),
                (
                    "OUTSTANDING RENT",
                    PDFFormatter.currency(report.overduePendingSummary.totalOutstandingRent),
                    report.overduePendingSummary.totalOverdueRent > 0 ? alertRed : navy,
                    "\(PDFFormatter.currency(report.overduePendingSummary.totalOverdueRent)) overdue"
                ),
                (
                    "ADVANCE BALANCE",
                    PDFFormatter.currency(report.advanceRent.remainingBalance),
                    navyAccent,
                    "\(PDFFormatter.currency(report.advanceRent.totalReceived)) received"
                ),
                (
                    "SECURITY DEPOSIT",
                    PDFFormatter.currency(report.securityDeposit.remainingRefundableAmount),
                    navy,
                    report.securityDeposit.refundStatus.rawValue
                )
            ]

            ensureSpace(cardHeight + 14)

            for (index, item) in cards.enumerated() {
                let x = marginX + CGFloat(index) * (cardWidth + spacing)
                let rect = CGRect(x: x, y: cursorY, width: cardWidth, height: cardHeight)
                drawRoundedRect(rect, radius: 7, fill: surfaceGrey, stroke: borderGrey)

                // Top color strip
                drawRoundedRect(
                    CGRect(x: rect.minX, y: rect.minY, width: rect.width, height: 3),
                    radius: 1.5,
                    fill: item.2,
                    stroke: nil
                )

                let titleAttrs: [NSAttributedString.Key: Any] = [
                    .font: UIFont.systemFont(ofSize: 7.0, weight: .bold),
                    .foregroundColor: textSecondary,
                    .kern: 0.4
                ]
                item.0.draw(in: CGRect(x: rect.minX + 9, y: rect.minY + 10, width: rect.width - 18, height: 11), withAttributes: titleAttrs)

                let valAttrs: [NSAttributedString.Key: Any] = [
                    .font: UIFont.systemFont(ofSize: 13.0, weight: .bold),
                    .foregroundColor: item.2
                ]
                item.1.draw(in: CGRect(x: rect.minX + 9, y: rect.minY + 23, width: rect.width - 18, height: 18), withAttributes: valAttrs)

                let subAttrs: [NSAttributedString.Key: Any] = [
                    .font: UIFont.systemFont(ofSize: 7.2, weight: .regular),
                    .foregroundColor: textSecondary
                ]
                item.3.draw(in: CGRect(x: rect.minX + 9, y: rect.minY + 41, width: rect.width - 18, height: 11), withAttributes: subAttrs)
            }

            cursorY += cardHeight + 16
        }

        // MARK: 3. Tenant & Property Cards (Side-by-Side)

        private func drawTenantAndPropertyCards() {
            let spacing: CGFloat = 12
            let colWidth = (contentWidth - spacing) / 2
            let cardHeight: CGFloat = 166
            ensureSpace(cardHeight + 18)

            let tenantRect = CGRect(x: marginX, y: cursorY, width: colWidth, height: cardHeight)
            let propertyRect = CGRect(x: marginX + colWidth + spacing, y: cursorY, width: colWidth, height: cardHeight)

            drawTenantCard(in: tenantRect)
            drawPropertyCard(in: propertyRect)

            cursorY += cardHeight + 14
        }

        private func drawTenantCard(in rect: CGRect) {
            drawRoundedRect(rect, radius: 8, fill: .white, stroke: borderGrey)
            drawCardHeaderBar(title: "1. TENANT PERSONAL INFORMATION", in: rect)

            let avatarRect = CGRect(x: rect.minX + 12, y: rect.minY + 31, width: 42, height: 42)
            if let data = report.tenant.profilePhotoData, let photo = UIImage(data: data) {
                drawClippedImage(photo, in: avatarRect, cornerRadius: 21)
            } else {
                drawRoundedRect(avatarRect, radius: 21, fill: navy, stroke: nil)
                let initials = Self.initials(from: report.tenant.fullName)
                let pStyle = NSMutableParagraphStyle()
                pStyle.alignment = .center
                initials.draw(
                    in: CGRect(x: avatarRect.minX, y: avatarRect.minY + 13, width: avatarRect.width, height: 18),
                    withAttributes: [
                        .font: UIFont.systemFont(ofSize: 13.5, weight: .bold),
                        .foregroundColor: UIColor.white,
                        .paragraphStyle: pStyle
                    ]
                )
            }

            report.tenant.fullName.draw(
                in: CGRect(x: avatarRect.maxX + 10, y: rect.minY + 34, width: rect.width - 78, height: 18),
                withAttributes: [
                    .font: UIFont.systemFont(ofSize: 12, weight: .bold),
                    .foregroundColor: textPrimary
                ]
            )
            "\(report.tenant.statusTag)  ·  ID: \(report.tenant.tenantCode)".draw(
                in: CGRect(x: avatarRect.maxX + 10, y: rect.minY + 53, width: rect.width - 78, height: 14),
                withAttributes: [
                    .font: UIFont.systemFont(ofSize: 8.2, weight: .medium),
                    .foregroundColor: textSecondary
                ]
            )

            let rows: [(String, String)] = [
                ("Phone", PDFFormatter.nonEmpty(report.tenant.phoneNumber)),
                ("Email", PDFFormatter.nonEmpty(report.tenant.email)),
                ("Emergency Contact", PDFFormatter.nonEmpty(report.tenant.emergencyContact)),
                ("Permanent Address", PDFFormatter.nonEmpty(report.tenant.permanentAddress))
            ]

            drawKeyValueRows(rows, startX: rect.minX + 12, startY: rect.minY + 82, width: rect.width - 24, labelWidth: 82)
        }

        private func drawPropertyCard(in rect: CGRect) {
            drawRoundedRect(rect, radius: 8, fill: .white, stroke: borderGrey)
            drawCardHeaderBar(title: "2. PROPERTY INFORMATION", in: rect)

            let thumbRect = CGRect(x: rect.minX + 12, y: rect.minY + 31, width: 58, height: 42)
            let propertyImage: UIImage? = {
                if let data = report.property.photoData, let img = UIImage(data: data) {
                    return img
                }
                return UIImage(named: report.property.category.thumbnailName)
            }()

            if let propertyImage {
                drawClippedImage(propertyImage, in: thumbRect, cornerRadius: 6)
            } else {
                drawRoundedRect(thumbRect, radius: 6, fill: surfaceGrey, stroke: borderGrey)
            }

            report.property.name.draw(
                in: CGRect(x: thumbRect.maxX + 10, y: rect.minY + 34, width: rect.width - 94, height: 18),
                withAttributes: [
                    .font: UIFont.systemFont(ofSize: 12, weight: .bold),
                    .foregroundColor: textPrimary
                ]
            )
            "\(report.property.category.rawValue)  ·  ID: \(report.property.propertyCode)".draw(
                in: CGRect(x: thumbRect.maxX + 10, y: rect.minY + 53, width: rect.width - 94, height: 14),
                withAttributes: [
                    .font: UIFont.systemFont(ofSize: 8.2, weight: .medium),
                    .foregroundColor: textSecondary
                ]
            )

            let rows: [(String, String)] = [
                ("Full Address", PDFFormatter.nonEmpty(report.property.fullAddress)),
                ("Rental Type", report.property.rentalType.rawValue),
                ("Occupancy Status", report.property.status.rawValue),
                ("Unit / Flat", PDFFormatter.nonEmpty(report.property.unit))
            ]

            drawKeyValueRows(rows, startX: rect.minX + 12, startY: rect.minY + 82, width: rect.width - 24, labelWidth: 82)
        }

        // MARK: 4. Lease Information

        private func drawLeaseInformationSection() {
            let leases = report.includedLeases.isEmpty ? (report.primaryLease.map { [$0] } ?? []) : report.includedLeases
            let headingHeight: CGFloat = 24
            ensureSpace(headingHeight + 90)
            drawSectionHeading("3. LEASE INFORMATION")

            guard !leases.isEmpty else {
                drawEmptyNotice("No lease records available for this selection.")
                return
            }

            for lease in leases {
                let endDateText = lease.endDate.map(ReportDateFormatter.shortDate) ?? "Ongoing"
                let renewalText = PDFFormatter.nonEmpty(lease.renewalInfo, fallback: "Not Recorded")
                let cardHeight: CGFloat = 88

                ensureSpace(cardHeight + 10)
                let rect = CGRect(x: marginX, y: cursorY, width: contentWidth, height: cardHeight)
                drawRoundedRect(rect, radius: 7, fill: surfaceGrey, stroke: borderGrey)

                let leftColWidth = (contentWidth - 36) / 2
                let leftRows: [(String, String)] = [
                    ("Lease ID", lease.leaseCode),
                    ("Lease Start Date", ReportDateFormatter.shortDate(lease.startDate)),
                    ("Lease End Date", endDateText),
                    ("Total Duration", lease.durationDescription(referenceDate: report.generatedAt))
                ]
                let rightRows: [(String, String)] = [
                    ("Monthly Rent", PDFFormatter.currency(lease.monthlyRent)),
                    ("Lease Status", lease.status.rawValue),
                    ("Payment Due Day", "\(OrdinalFormatter.string(from: lease.rentDueDay)) of every month"),
                    ("Renewal Info", renewalText)
                ]

                drawKeyValueRows(leftRows, startX: rect.minX + 12, startY: rect.minY + 10, width: leftColWidth, labelWidth: 92)
                drawKeyValueRows(rightRows, startX: rect.minX + 24 + leftColWidth, startY: rect.minY + 10, width: leftColWidth, labelWidth: 92)

                cursorY += cardHeight + 10
            }

            cursorY += 4
        }

        // MARK: 5. Advance Rent Details (Separate Section - No Installments)

        private func drawAdvanceRentSection() {
            let adv = report.advanceRent
            let refs = adv.transactionReferences.isEmpty ? "Not Recorded" : adv.transactionReferences.joined(separator: ", ")
            let cardHeight: CGFloat = 76
            ensureSpace(cardHeight + 34)

            drawSectionHeading("4. ADVANCE RENT DETAILS (SEPARATE FROM SECURITY DEPOSIT)")
            let rect = CGRect(x: marginX, y: cursorY, width: contentWidth, height: cardHeight)
            drawRoundedRect(rect, radius: 7, fill: .white, stroke: borderGrey)

            let colW = (contentWidth - 36) / 2
            let leftRows: [(String, String)] = [
                ("Total Advance Required", PDFFormatter.currency(adv.totalRequired)),
                ("Total Advance Received", PDFFormatter.currency(adv.totalReceived)),
                ("Adjusted Against Rent", PDFFormatter.currency(adv.adjustedAgainstRent))
            ]
            let rightRows: [(String, String)] = [
                ("Remaining Advance Balance", PDFFormatter.currency(adv.remainingBalance)),
                ("Advance Payment Date", ReportDateFormatter.optionalDate(adv.paymentDate)),
                ("Transaction Reference(s)", refs)
            ]

            drawKeyValueRows(leftRows, startX: rect.minX + 12, startY: rect.minY + 11, width: colW, labelWidth: 120)
            drawKeyValueRows(rightRows, startX: rect.minX + 24 + colW, startY: rect.minY + 11, width: colW, labelWidth: 124)

            cursorY += cardHeight + 14
        }

        // MARK: 6. Security Deposit Details (Separate Section)

        private func drawSecurityDepositSection() {
            let dep = report.securityDeposit
            let cardHeight: CGFloat = dep.deductionNotes.isEmpty ? 88 : 104
            ensureSpace(cardHeight + 34)

            drawSectionHeading("5. SECURITY DEPOSIT DETAILS (NON-RENTAL LIABILITY)")
            let rect = CGRect(x: marginX, y: cursorY, width: contentWidth, height: cardHeight)
            drawRoundedRect(rect, radius: 7, fill: .white, stroke: borderGrey)

            let colW = (contentWidth - 36) / 2
            let leftRows: [(String, String)] = [
                ("Deposit Required", PDFFormatter.currency(dep.totalRequired)),
                ("Deposit Received", PDFFormatter.currency(dep.totalReceived)),
                ("Refundable Balance", PDFFormatter.currency(dep.refundableBalance)),
                ("Deposit Deductions", PDFFormatter.currency(dep.deductionsAmount))
            ]
            let rightRows: [(String, String)] = [
                ("Amount Refunded", PDFFormatter.currency(dep.amountRefunded)),
                ("Remaining Refundable", PDFFormatter.currency(dep.remainingRefundableAmount)),
                ("Refund Date", ReportDateFormatter.optionalDate(dep.refundDate, fallback: "Pending / Not Applicable")),
                ("Refund Status", dep.refundStatus.rawValue)
            ]

            drawKeyValueRows(leftRows, startX: rect.minX + 12, startY: rect.minY + 10, width: colW, labelWidth: 112)
            drawKeyValueRows(rightRows, startX: rect.minX + 24 + colW, startY: rect.minY + 10, width: colW, labelWidth: 112)

            if !dep.deductionNotes.isEmpty {
                let noteRect = CGRect(x: rect.minX + 12, y: rect.maxY - 22, width: rect.width - 24, height: 14)
                "Deduction Notes: \(dep.deductionNotes)".draw(
                    in: noteRect,
                    withAttributes: [
                        .font: UIFont.systemFont(ofSize: 7.8, weight: .medium),
                        .foregroundColor: textSecondary
                    ]
                )
            }

            cursorY += cardHeight + 14
        }

        // MARK: 7. Overdue & Pending Summary

        private func drawOverduePendingSummarySection() {
            let summary = report.overduePendingSummary
            let boxHeight: CGFloat = 80
            ensureSpace(boxHeight + 34)

            drawSectionHeading("6. OVERDUE & PENDING RENT SUMMARY")
            let rect = CGRect(x: marginX, y: cursorY, width: contentWidth, height: boxHeight)
            drawRoundedRect(rect, radius: 7, fill: surfaceGrey, stroke: borderGrey)

            let spacing: CGFloat = 8
            let itemW = (contentWidth - 24 - spacing * 4) / 5
            let metrics: [(String, String, UIColor)] = [
                ("TOTAL OUTSTANDING", PDFFormatter.currency(summary.totalOutstandingRent), navy),
                ("OVERDUE (PAST DUE)", PDFFormatter.currency(summary.totalOverdueRent), summary.totalOverdueRent > 0 ? alertRed : positiveGreen),
                ("FUTURE PENDING", PDFFormatter.currency(summary.totalPendingRent), navyAccent),
                ("PARTIALLY PAID BAL.", PDFFormatter.currency(summary.partiallyPaidRent), summary.partiallyPaidRent > 0 ? warningAmber : textPrimary),
                ("ADVANCE BALANCE", PDFFormatter.currency(summary.outstandingAdvanceBalance), textPrimary)
            ]

            for (idx, metric) in metrics.enumerated() {
                let itemRect = CGRect(x: rect.minX + 12 + CGFloat(idx) * (itemW + spacing), y: rect.minY + 12, width: itemW, height: 42)
                drawRoundedRect(itemRect, radius: 5, fill: .white, stroke: borderGrey)

                metric.0.draw(
                    in: CGRect(x: itemRect.minX + 6, y: itemRect.minY + 7, width: itemRect.width - 12, height: 10),
                    withAttributes: [
                        .font: UIFont.systemFont(ofSize: 6.2, weight: .bold),
                        .foregroundColor: textSecondary
                    ]
                )
                metric.1.draw(
                    in: CGRect(x: itemRect.minX + 6, y: itemRect.minY + 20, width: itemRect.width - 12, height: 16),
                    withAttributes: [
                        .font: UIFont.systemFont(ofSize: 10.5, weight: .bold),
                        .foregroundColor: metric.2
                    ]
                )
            }

            let footnote = "Calculation Date: \(ReportDateFormatter.shortDate(summary.calculationDate)). Overdue rent reflects unpaid past-due monthly rent only. Security deposits and advance rent are excluded from overdue rent totals."
            footnote.draw(
                in: CGRect(x: rect.minX + 12, y: rect.maxY - 20, width: rect.width - 24, height: 14),
                withAttributes: [
                    .font: UIFont.systemFont(ofSize: 7.2, weight: .regular),
                    .foregroundColor: textSecondary
                ]
            )

            cursorY += boxHeight + 16
        }

        // MARK: 8. Monthly Rent History Table

        private func drawMonthlyRentHistorySection() {
            let sectionNum = "7"
            ensureSpace(78)
            drawSectionHeading("\(sectionNum). COMPLETE MONTHLY RENT HISTORY")

            guard !report.monthlyRentRecords.isEmpty else {
                drawEmptyNotice("No monthly rent periods fall within the selected report range.")
                return
            }

            // Columns sum to 544pt
            let colWidths: [CGFloat] = [144, 96, 96, 96, 112]
            let headers = ["Month", "Rent Due", "Amount Paid", "Balance", "Status"]
            let rowHeight: CGFloat = 23

            func drawHeader() {
                let rect = CGRect(x: marginX, y: cursorY, width: contentWidth, height: 22)
                cg.setFillColor(navy.cgColor)
                cg.fill(rect)

                var x = marginX
                for (index, title) in headers.enumerated() {
                    let style = NSMutableParagraphStyle()
                    style.alignment = (index == 0) ? .left : ((index == 4) ? .center : .right)
                    title.draw(
                        in: CGRect(x: x + 8, y: rect.minY + 6, width: colWidths[index] - 16, height: 12),
                        withAttributes: [
                            .font: UIFont.systemFont(ofSize: 8.0, weight: .bold),
                            .foregroundColor: UIColor.white,
                            .paragraphStyle: style
                        ]
                    )
                    x += colWidths[index]
                }
                cursorY += rect.height
            }

            drawHeader()

            for (idx, record) in report.monthlyRentRecords.enumerated() {
                ensureSpace(rowHeight + 2, repeatHeader: drawHeader)

                let rowRect = CGRect(x: marginX, y: cursorY, width: contentWidth, height: rowHeight)
                cg.setFillColor((idx % 2 == 0 ? UIColor.white : rowAltGrey).cgColor)
                cg.fill(rowRect)
                cg.setStrokeColor(borderGrey.cgColor)
                cg.setLineWidth(0.5)
                cg.stroke(rowRect)

                let values = [
                    record.monthLabel,
                    PDFFormatter.currency(record.rentDue),
                    PDFFormatter.currency(record.amountPaid),
                    PDFFormatter.currency(record.balance)
                ]

                var x = marginX
                for (cIdx, value) in values.enumerated() {
                    let style = NSMutableParagraphStyle()
                    style.alignment = (cIdx == 0) ? .left : .right
                    let textColor: UIColor = (cIdx == 3 && record.balance > 0) ? alertRed : textPrimary
                    let weight: UIFont.Weight = (cIdx == 0 || (cIdx == 3 && record.balance > 0)) ? .semibold : .regular
                    value.draw(
                        in: CGRect(x: x + 8, y: rowRect.minY + 6, width: colWidths[cIdx] - 16, height: 12),
                        withAttributes: [
                            .font: UIFont.systemFont(ofSize: 8.3, weight: weight),
                            .foregroundColor: textColor,
                            .paragraphStyle: style
                        ]
                    )
                    x += colWidths[cIdx]
                }

                // Status Pill
                let pillW: CGFloat = 78
                let pillH: CGFloat = 15
                let pillRect = CGRect(
                    x: x + (colWidths[4] - pillW) / 2,
                    y: rowRect.minY + (rowHeight - pillH) / 2,
                    width: pillW,
                    height: pillH
                )
                drawRoundedRect(
                    pillRect,
                    radius: pillH / 2,
                    fill: PDFFormatter.backgroundColor(for: record.status),
                    stroke: PDFFormatter.color(for: record.status).withAlphaComponent(0.35)
                )
                let pStyle = NSMutableParagraphStyle()
                pStyle.alignment = .center
                record.status.rawValue.draw(
                    in: CGRect(x: pillRect.minX + 2, y: pillRect.minY + 2.5, width: pillRect.width - 4, height: 11),
                    withAttributes: [
                        .font: UIFont.systemFont(ofSize: 7.0, weight: .bold),
                        .foregroundColor: PDFFormatter.color(for: record.status),
                        .paragraphStyle: pStyle
                    ]
                )

                cursorY += rowHeight
            }

            // Totals Summary Footer Box
            let totals = report.monthlyRentTotals
            let footerHeight: CGFloat = 46
            ensureSpace(footerHeight + 16)
            let totalsRect = CGRect(x: marginX, y: cursorY, width: contentWidth, height: footerHeight)
            cg.setFillColor(surfaceGrey.cgColor)
            cg.fill(totalsRect)
            cg.setStrokeColor(navy.cgColor)
            cg.setLineWidth(1.0)
            cg.stroke(totalsRect)

            let rightStyle = NSMutableParagraphStyle()
            rightStyle.alignment = .right
            "TOTAL".draw(
                in: CGRect(x: totalsRect.minX + 8, y: totalsRect.minY + 7, width: colWidths[0] - 16, height: 13),
                withAttributes: [.font: UIFont.systemFont(ofSize: 8.5, weight: .bold), .foregroundColor: navy]
            )
            PDFFormatter.currency(totals.totalRentExpected).draw(
                in: CGRect(x: totalsRect.minX + colWidths[0] + 8, y: totalsRect.minY + 7, width: colWidths[1] - 16, height: 13),
                withAttributes: [.font: UIFont.systemFont(ofSize: 8.5, weight: .bold), .foregroundColor: textPrimary, .paragraphStyle: rightStyle]
            )
            PDFFormatter.currency(totals.totalRentCollected).draw(
                in: CGRect(x: totalsRect.minX + colWidths[0] + colWidths[1] + 8, y: totalsRect.minY + 7, width: colWidths[2] - 16, height: 13),
                withAttributes: [.font: UIFont.systemFont(ofSize: 8.5, weight: .bold), .foregroundColor: positiveGreen, .paragraphStyle: rightStyle]
            )
            PDFFormatter.currency(totals.totalOutstandingRent).draw(
                in: CGRect(x: totalsRect.minX + colWidths[0] + colWidths[1] + colWidths[2] + 8, y: totalsRect.minY + 7, width: colWidths[3] - 16, height: 13),
                withAttributes: [.font: UIFont.systemFont(ofSize: 8.5, weight: .bold), .foregroundColor: totals.totalOutstandingRent > 0 ? alertRed : positiveGreen, .paragraphStyle: rightStyle]
            )

            let countsLine = "Paid Months: \(totals.paidMonthsCount)   |   Partially Paid Months: \(totals.partiallyPaidMonthsCount)   |   Overdue Months: \(totals.overdueMonthsCount)   |   Future Pending: \(totals.pendingMonthsCount)   |   Overdue Total: \(PDFFormatter.currency(totals.totalOverdueRent))   |   Pending Total: \(PDFFormatter.currency(totals.totalPendingRent))"
            countsLine.draw(
                in: CGRect(x: totalsRect.minX + 8, y: totalsRect.minY + 26, width: totalsRect.width - 16, height: 14),
                withAttributes: [
                    .font: UIFont.systemFont(ofSize: 7.4, weight: .medium),
                    .foregroundColor: textSecondary
                ]
            )

            cursorY += footerHeight + 16
        }

        // MARK: 9. Complete Transaction History Table

        private func drawTransactionHistorySection() {
            let sectionNum = report.includesMonthlyRentSection ? "8" : "7"
            ensureSpace(80)
            drawSectionHeading("\(sectionNum). COMPLETE TRANSACTION HISTORY (\(report.transactions.count) RECORDS)")

            guard !report.transactions.isEmpty else {
                drawEmptyNotice("No financial transactions recorded for this tenant within the selected period.")
                return
            }

            // Columns sum to 544pt
            let colWidths: [CGFloat] = [94, 128, 134, 96, 92]
            let headers = ["Date / Txn ID", "Category / Method", "Reference / Month", "Status", "Amount"]

            func drawHeader() {
                let rect = CGRect(x: marginX, y: cursorY, width: contentWidth, height: 22)
                cg.setFillColor(navy.cgColor)
                cg.fill(rect)

                var x = marginX
                for (index, title) in headers.enumerated() {
                    let style = NSMutableParagraphStyle()
                    style.alignment = (index == 4) ? .right : ((index == 3) ? .center : .left)
                    title.draw(
                        in: CGRect(x: x + 6, y: rect.minY + 6, width: colWidths[index] - 12, height: 12),
                        withAttributes: [
                            .font: UIFont.systemFont(ofSize: 7.8, weight: .bold),
                            .foregroundColor: UIColor.white,
                            .paragraphStyle: style
                        ]
                    )
                    x += colWidths[index]
                }
                cursorY += rect.height
            }

            drawHeader()

            let primaryAttrs: [NSAttributedString.Key: Any] = [
                .font: UIFont.systemFont(ofSize: 7.8, weight: .semibold),
                .foregroundColor: textPrimary
            ]
            let secondaryAttrs: [NSAttributedString.Key: Any] = [
                .font: UIFont.systemFont(ofSize: 6.9, weight: .regular),
                .foregroundColor: textSecondary
            ]
            let notesAttrs: [NSAttributedString.Key: Any] = [
                .font: UIFont.italicSystemFont(ofSize: 6.9),
                .foregroundColor: textSecondary
            ]

            for (idx, txn) in report.transactions.enumerated() {
                let noteText = txn.notes.trimmingCharacters(in: .whitespacesAndNewlines)
                let notesHeight: CGFloat = {
                    guard !noteText.isEmpty else { return 0 }
                    let measured = ("Note: " + noteText as NSString).boundingRect(
                        with: CGSize(width: contentWidth - 14, height: 200),
                        options: [.usesLineFragmentOrigin, .usesFontLeading],
                        attributes: notesAttrs,
                        context: nil
                    )
                    return ceil(measured.height) + 4
                }()

                let rowHeight = 29 + notesHeight
                ensureSpace(rowHeight + 2, repeatHeader: drawHeader)

                let rowRect = CGRect(x: marginX, y: cursorY, width: contentWidth, height: rowHeight)
                cg.setFillColor((idx % 2 == 0 ? UIColor.white : rowAltGrey).cgColor)
                cg.fill(rowRect)
                cg.setStrokeColor(borderGrey.cgColor)
                cg.setLineWidth(0.5)
                cg.stroke(rowRect)

                var x = marginX

                // Column 1: Date & Txn ID
                ReportDateFormatter.shortDate(txn.date).draw(
                    in: CGRect(x: x + 6, y: rowRect.minY + 4, width: colWidths[0] - 12, height: 11),
                    withAttributes: primaryAttrs
                )
                txn.transactionCode.draw(
                    in: CGRect(x: x + 6, y: rowRect.minY + 16, width: colWidths[0] - 12, height: 10),
                    withAttributes: secondaryAttrs
                )
                x += colWidths[0]

                // Column 2: Category & Method
                txn.category.rawValue.draw(
                    in: CGRect(x: x + 6, y: rowRect.minY + 4, width: colWidths[1] - 12, height: 11),
                    withAttributes: primaryAttrs
                )
                txn.paymentMethod.rawValue.draw(
                    in: CGRect(x: x + 6, y: rowRect.minY + 16, width: colWidths[1] - 12, height: 10),
                    withAttributes: secondaryAttrs
                )
                x += colWidths[1]

                // Column 3: Reference & Allocated Month
                let refDisplay = PDFFormatter.nonEmpty(txn.referenceNumber, fallback: "—")
                refDisplay.draw(
                    in: CGRect(x: x + 6, y: rowRect.minY + 4, width: colWidths[2] - 12, height: 11),
                    withAttributes: primaryAttrs
                )
                let allocText = txn.allocatedMonth.map { "For \(ReportDateFormatter.monthYear($0))" } ?? "General / Non-monthly"
                allocText.draw(
                    in: CGRect(x: x + 6, y: rowRect.minY + 16, width: colWidths[2] - 12, height: 10),
                    withAttributes: secondaryAttrs
                )
                x += colWidths[2]

                // Column 4: Status Badge
                let statusColor = PDFFormatter.color(for: txn.paymentStatus)
                let pillW: CGFloat = 76
                let pillH: CGFloat = 14
                let pillRect = CGRect(
                    x: x + (colWidths[3] - pillW) / 2,
                    y: rowRect.minY + 7,
                    width: pillW,
                    height: pillH
                )
                drawRoundedRect(
                    pillRect,
                    radius: pillH / 2,
                    fill: statusColor.withAlphaComponent(0.12),
                    stroke: statusColor.withAlphaComponent(0.35)
                )
                let centerStyle = NSMutableParagraphStyle()
                centerStyle.alignment = .center
                txn.paymentStatus.rawValue.draw(
                    in: CGRect(x: pillRect.minX + 2, y: pillRect.minY + 2, width: pillRect.width - 4, height: 10),
                    withAttributes: [
                        .font: UIFont.systemFont(ofSize: 6.7, weight: .bold),
                        .foregroundColor: statusColor,
                        .paragraphStyle: centerStyle
                    ]
                )
                x += colWidths[3]

                // Column 5: Amount
                let rightStyle = NSMutableParagraphStyle()
                rightStyle.alignment = .right
                let amountPrefix = (txn.category == .securityDepositRefund) ? "-" : ""
                let amountColor: UIColor = (txn.category == .securityDepositRefund) ? warningAmber : textPrimary
                "\(amountPrefix)\(PDFFormatter.currency(txn.amount))".draw(
                    in: CGRect(x: x + 6, y: rowRect.minY + 8, width: colWidths[4] - 12, height: 12),
                    withAttributes: [
                        .font: UIFont.systemFont(ofSize: 8.2, weight: .bold),
                        .foregroundColor: amountColor,
                        .paragraphStyle: rightStyle
                    ]
                )

                // Optional wrapped notes line
                if !noteText.isEmpty {
                    ("Note: " + noteText).draw(
                        in: CGRect(x: marginX + 6, y: rowRect.minY + 28, width: contentWidth - 12, height: notesHeight),
                        withAttributes: notesAttrs
                    )
                }

                cursorY += rowHeight
            }

            cursorY += 16
        }

        // MARK: Disclaimer

        private func drawStatementDisclaimer() {
            let boxHeight: CGFloat = 38
            ensureSpace(boxHeight + 8)
            let rect = CGRect(x: marginX, y: cursorY, width: contentWidth, height: boxHeight)
            drawRoundedRect(rect, radius: 6, fill: surfaceGrey, stroke: borderGrey)

            let text = "Statement Accuracy Notice: This report is generated locally from saved property, lease, and transaction records strictly for \(report.tenant.fullName) at \(report.property.name). Advance rent and security deposits are accounted for separately from monthly rental income and overdue rent totals. Please retain this document for your records."
            text.draw(
                in: CGRect(x: rect.minX + 10, y: rect.minY + 7, width: rect.width - 20, height: 26),
                withAttributes: [
                    .font: UIFont.systemFont(ofSize: 7.2, weight: .regular),
                    .foregroundColor: textSecondary
                ]
            )
            cursorY += boxHeight + 8
        }

        // MARK: Reusable Drawing Primitives

        private func drawSectionHeading(_ title: String) {
            let rect = CGRect(x: marginX, y: cursorY, width: contentWidth, height: 18)
            title.draw(
                in: CGRect(x: rect.minX, y: rect.minY + 1, width: rect.width, height: 13),
                withAttributes: [
                    .font: UIFont.systemFont(ofSize: 9.2, weight: .bold),
                    .foregroundColor: navy,
                    .kern: 0.45
                ]
            )
            cg.setStrokeColor(navy.cgColor)
            cg.setLineWidth(1.2)
            cg.move(to: CGPoint(x: rect.minX, y: rect.maxY - 2))
            cg.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY - 2))
            cg.strokePath()
            cursorY += rect.height + 6
        }

        private func drawCardHeaderBar(title: String, in rect: CGRect) {
            let headerRect = CGRect(x: rect.minX, y: rect.minY, width: rect.width, height: 22)
            let path = UIBezierPath(
                roundedRect: headerRect,
                byRoundingCorners: [.topLeft, .topRight],
                cornerRadii: CGSize(width: 8, height: 8)
            )
            cg.saveGState()
            cg.setFillColor(surfaceGrey.cgColor)
            path.fill()
            cg.setStrokeColor(borderGrey.cgColor)
            cg.setLineWidth(0.7)
            cg.move(to: CGPoint(x: headerRect.minX, y: headerRect.maxY))
            cg.addLine(to: CGPoint(x: headerRect.maxX, y: headerRect.maxY))
            cg.strokePath()
            cg.restoreGState()

            title.draw(
                in: CGRect(x: headerRect.minX + 10, y: headerRect.minY + 6, width: headerRect.width - 20, height: 12),
                withAttributes: [
                    .font: UIFont.systemFont(ofSize: 7.4, weight: .bold),
                    .foregroundColor: navy,
                    .kern: 0.4
                ]
            )
        }

        private func drawKeyValueRows(
            _ rows: [(String, String)],
            startX: CGFloat,
            startY: CGFloat,
            width: CGFloat,
            labelWidth: CGFloat
        ) {
            var y = startY
            let labelAttrs: [NSAttributedString.Key: Any] = [
                .font: UIFont.systemFont(ofSize: 7.6, weight: .medium),
                .foregroundColor: textSecondary
            ]
            let valueAttrs: [NSAttributedString.Key: Any] = [
                .font: UIFont.systemFont(ofSize: 7.8, weight: .semibold),
                .foregroundColor: textPrimary
            ]

            for (label, value) in rows {
                let valueWidth = width - labelWidth - 6
                let measured = (value as NSString).boundingRect(
                    with: CGSize(width: valueWidth, height: 34),
                    options: [.usesLineFragmentOrigin, .usesFontLeading],
                    attributes: valueAttrs,
                    context: nil
                )
                let height = max(14, min(28, ceil(measured.height) + 2))
                label.draw(in: CGRect(x: startX, y: y, width: labelWidth, height: 13), withAttributes: labelAttrs)
                value.draw(in: CGRect(x: startX + labelWidth + 6, y: y, width: valueWidth, height: height), withAttributes: valueAttrs)
                y += height + 3
            }
        }

        private func drawEmptyNotice(_ message: String) {
            let rect = CGRect(x: marginX, y: cursorY, width: contentWidth, height: 34)
            drawRoundedRect(rect, radius: 6, fill: surfaceGrey, stroke: borderGrey)
            let pStyle = NSMutableParagraphStyle()
            pStyle.alignment = .center
            message.draw(
                in: CGRect(x: rect.minX + 12, y: rect.minY + 11, width: rect.width - 24, height: 14),
                withAttributes: [
                    .font: UIFont.systemFont(ofSize: 8.5, weight: .medium),
                    .foregroundColor: textSecondary,
                    .paragraphStyle: pStyle
                ]
            )
            cursorY += rect.height + 16
        }

        private func drawRoundedRect(_ rect: CGRect, radius: CGFloat, fill: UIColor, stroke: UIColor?) {
            let path = UIBezierPath(roundedRect: rect, cornerRadius: radius)
            cg.saveGState()
            fill.setFill()
            path.fill()
            if let stroke {
                stroke.setStroke()
                path.lineWidth = 0.75
                path.stroke()
            }
            cg.restoreGState()
        }

        private func drawClippedImage(_ image: UIImage, in rect: CGRect, cornerRadius: CGFloat) {
            let path = UIBezierPath(roundedRect: rect, cornerRadius: cornerRadius)
            cg.saveGState()
            path.addClip()

            let imageSize = image.size
            if imageSize.width > 0 && imageSize.height > 0 {
                let scale = max(rect.width / imageSize.width, rect.height / imageSize.height)
                let drawSize = CGSize(width: imageSize.width * scale, height: imageSize.height * scale)
                let drawOrigin = CGPoint(
                    x: rect.midX - drawSize.width / 2,
                    y: rect.midY - drawSize.height / 2
                )
                image.draw(in: CGRect(origin: drawOrigin, size: drawSize))
            }

            cg.restoreGState()
            borderGrey.setStroke()
            path.lineWidth = 0.75
            path.stroke()
        }

        private static func initials(from name: String) -> String {
            let parts = name.split(separator: " ").prefix(2)
            let letters = parts.compactMap { $0.first.map { String($0).uppercased() } }.joined()
            return letters.isEmpty ? "T" : letters
        }
    }
}
