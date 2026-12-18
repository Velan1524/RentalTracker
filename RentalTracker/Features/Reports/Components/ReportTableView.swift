//
//  ReportTableView.swift
//  RentalTracker
//
//  Structured monthly rent schedule and transaction table views matching the PDF design.
//

import SwiftUI

struct MonthlyRentTableView: View {
    let records: [MonthlyRentRecord]
    let totals: MonthlyRentTotals

    private let navy = Color(red: 0.08, green: 0.16, blue: 0.31)

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text("Month").frame(maxWidth: .infinity, alignment: .leading)
                Text("Due").frame(width: 68, alignment: .trailing)
                Text("Paid").frame(width: 68, alignment: .trailing)
                Text("Status").frame(width: 78, alignment: .center)
            }
            .font(.caption2.weight(.bold))
            .foregroundStyle(Color.white)
            .padding(.horizontal, 12)
            .padding(.vertical, 9)
            .background(navy)

            if records.isEmpty {
                Text("No monthly rent records in this period.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 20)
            } else {
                ForEach(Array(records.enumerated()), id: \.element.id) { index, record in
                    HStack(spacing: 6) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(record.monthLabel)
                                .font(.caption.weight(.semibold))
                                .lineLimit(1)
                            if record.balance > 0 {
                                Text("Bal: \(CurrencyFormatter.string(from: record.balance))")
                                    .font(.caption2)
                                    .foregroundStyle(record.status == .overdue ? Color.red : Color.secondary)
                            }
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)

                        Text(CurrencyFormatter.string(from: record.rentDue))
                            .font(.caption2.monospacedDigit())
                            .frame(width: 68, alignment: .trailing)

                        Text(CurrencyFormatter.string(from: record.amountPaid))
                            .font(.caption2.weight(.medium).monospacedDigit())
                            .foregroundStyle(record.amountPaid > 0 ? Color(red: 0.10, green: 0.56, blue: 0.34) : .secondary)
                            .frame(width: 68, alignment: .trailing)

                        MonthlyStatusPill(status: record.status)
                            .frame(width: 78, alignment: .center)
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 9)
                    .background(index % 2 == 0 ? Color(.secondarySystemGroupedBackground) : Color(.tertiarySystemGroupedBackground).opacity(0.6))

                    Divider()
                }

                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Text("Total")
                            .font(.caption.weight(.bold))
                            .foregroundStyle(navy)
                            .frame(maxWidth: .infinity, alignment: .leading)
                        Text(CurrencyFormatter.string(from: totals.totalRentExpected))
                            .font(.caption.weight(.bold).monospacedDigit())
                            .frame(width: 68, alignment: .trailing)
                        Text(CurrencyFormatter.string(from: totals.totalRentCollected))
                            .font(.caption.weight(.bold).monospacedDigit())
                            .foregroundStyle(Color(red: 0.10, green: 0.56, blue: 0.34))
                            .frame(width: 68, alignment: .trailing)
                        Text(CurrencyFormatter.string(from: totals.totalOutstandingRent))
                            .font(.caption.weight(.bold).monospacedDigit())
                            .foregroundStyle(totals.totalOutstandingRent > 0 ? Color.red : Color(red: 0.10, green: 0.56, blue: 0.34))
                            .frame(width: 78, alignment: .center)
                    }

                    Text("Paid: \(totals.paidMonthsCount)  ·  Partial: \(totals.partiallyPaidMonthsCount)  ·  Overdue: \(totals.overdueMonthsCount)  ·  Pending: \(totals.pendingMonthsCount)")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 10)
                .background(navy.opacity(0.06))
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .stroke(Color(.separator).opacity(0.45), lineWidth: 0.8)
        )
    }
}

struct MonthlyStatusPill: View {
    let status: MonthlyRentStatus

    var body: some View {
        let color = Color(uiColor: PDFFormatter.color(for: status))
        Text(status.rawValue)
            .font(.system(size: 9.5, weight: .bold))
            .foregroundStyle(color)
            .lineLimit(1)
            .minimumScaleFactor(0.8)
            .padding(.horizontal, 7)
            .padding(.vertical, 3)
            .background(color.opacity(0.12), in: Capsule())
    }
}

struct TransactionHistoryRowView: View {
    let transaction: FinancialTransaction

    var body: some View {
        let statusColor = Color(uiColor: PDFFormatter.color(for: transaction.paymentStatus))
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .top, spacing: 10) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(transaction.category.rawValue)
                        .font(.subheadline.weight(.semibold))
                    Text("\(ReportDateFormatter.shortDate(transaction.date))  ·  \(transaction.transactionCode)")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }

                Spacer(minLength: 8)

                VStack(alignment: .trailing, spacing: 3) {
                    let prefix = transaction.category == .securityDepositRefund ? "-" : ""
                    Text("\(prefix)\(CurrencyFormatter.string(from: transaction.amount))")
                        .font(.subheadline.weight(.bold).monospacedDigit())
                        .foregroundStyle(transaction.category == .securityDepositRefund ? Color.orange : .primary)

                    Text(transaction.paymentStatus.rawValue)
                        .font(.system(size: 9.5, weight: .bold))
                        .foregroundStyle(statusColor)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 2)
                        .background(statusColor.opacity(0.12), in: Capsule())
                }
            }

            HStack(spacing: 8) {
                Label(transaction.paymentMethod.rawValue, systemImage: "creditcard")
                if !transaction.referenceNumber.isEmpty {
                    Text("·")
                    Text("Ref: \(transaction.referenceNumber)")
                }
                if let month = transaction.allocatedMonth {
                    Text("·")
                    Text(ReportDateFormatter.monthYear(month))
                }
            }
            .font(.caption2)
            .foregroundStyle(.secondary)
            .lineLimit(1)

            if !transaction.notes.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                Text(transaction.notes)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .italic()
            }
        }
        .padding(12)
        .background(Color(.tertiarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }
}
