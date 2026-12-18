//
//  DashboardView.swift
//  RentalTracker
//
//  Home screen: portfolio summary, upcoming rent due dates, recently added properties.
//

import SwiftUI

struct DashboardView: View {
    @StateObject private var viewModel: DashboardViewModel
    @State private var showingAddSheet = false

    private let store: PropertyStore
    private let userProfile: UserProfile?
    private let onLock: () -> Void
    private let onSignOut: () -> Void
    private let onSeeAll: () -> Void

    private let gridColumns = [GridItem(.flexible(), spacing: 14), GridItem(.flexible(), spacing: 14)]

    init(
        store: PropertyStore,
        userProfile: UserProfile? = nil,
        onLock: @escaping () -> Void,
        onSignOut: @escaping () -> Void = {},
        onSeeAll: @escaping () -> Void
    ) {
        self.store = store
        self.userProfile = userProfile
        self.onLock = onLock
        self.onSignOut = onSignOut
        self.onSeeAll = onSeeAll
        _viewModel = StateObject(wrappedValue: DashboardViewModel(store: store))
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    heroCard
                    statsGrid
                    upcomingSection
                    recentSection
                }
                .padding(.horizontal, Theme.screenPadding)
                .padding(.vertical, 12)
            }
            .background(AppBackground())
            .navigationTitle("Dashboard")
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    HStack(spacing: 14) {
                        Button {
                            onLock()
                        } label: {
                            Image(systemName: "lock.fill")
                        }
                        .accessibilityLabel("Lock app")

                        Menu {
                            if let userProfile {
                                Section {
                                    if !userProfile.fullName.isEmpty {
                                        Label(userProfile.fullName, systemImage: "person.fill")
                                    }
                                    if !userProfile.email.isEmpty {
                                        Label(userProfile.email, systemImage: "envelope.fill")
                                    }
                                    Label("Signed in with \(userProfile.authProvider.displayName)", systemImage: "checkmark.shield.fill")
                                }
                            }
                            Button(role: .destructive) {
                                onSignOut()
                            } label: {
                                Label("Sign Out", systemImage: "rectangle.portrait.and.arrow.right")
                            }
                        } label: {
                            Image(systemName: "person.crop.circle")
                        }
                        .accessibilityLabel("Account menu")
                    }
                }
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button {
                        showingAddSheet = true
                    } label: {
                        Image(systemName: "plus.circle.fill")
                    }
                    .accessibilityLabel("Add property")
                }
            }
            .navigationDestination(for: UUID.self) { id in
                PropertyDetailView(propertyID: id, store: store)
            }
            .sheet(isPresented: $showingAddSheet) {
                PropertyFormView(store: store, mode: .add)
            }
        }
    }

    // MARK: - Sections

    private var heroCard: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(viewModel.greeting)
                .font(.subheadline.weight(.medium))
                .foregroundStyle(Color.white.opacity(0.85))

            Text("Monthly rental income")
                .font(.headline)
                .foregroundStyle(Color.white)

            Text(CurrencyFormatter.string(from: viewModel.monthlyIncome))
                .font(.system(size: 38, weight: .bold, design: .rounded))
                .foregroundStyle(Color.white)
                .minimumScaleFactor(0.6)
                .lineLimit(1)

            Text("\(viewModel.activeLeases) active leases · \(viewModel.vacantCount) vacant")
                .font(.footnote.weight(.medium))
                .foregroundStyle(Color.white.opacity(0.85))
                .padding(.top, 2)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(22)
        .background(Theme.gradient, in: RoundedRectangle(cornerRadius: 26, style: .continuous))
        .shadow(color: Theme.primary.opacity(0.30), radius: 16, x: 0, y: 8)
    }

    private var statsGrid: some View {
        LazyVGrid(columns: gridColumns, spacing: 14) {
            StatCard(
                title: "Total Properties",
                value: "\(viewModel.totalProperties)",
                symbolName: "building.2.fill",
                tint: Theme.primary
            )
            StatCard(
                title: "Active Leases",
                value: "\(viewModel.activeLeases)",
                symbolName: "doc.text.fill",
                tint: OccupancyStatus.occupied.color
            )
            StatCard(
                title: "Vacant Units",
                value: "\(viewModel.vacantCount)",
                symbolName: "door.left.hand.open",
                tint: OccupancyStatus.vacant.color
            )
            StatCard(
                title: "Notice Period",
                value: "\(viewModel.noticeCount)",
                symbolName: "hourglass",
                tint: OccupancyStatus.noticePeriod.color
            )
        }
    }

    private var upcomingSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            sectionHeader("Upcoming Rent Due", actionTitle: nil)

            if viewModel.upcomingRents.isEmpty {
                EmptyStateView(
                    symbolName: "calendar.badge.checkmark",
                    title: "Nothing due",
                    message: "Rent reminders for occupied units will show up here."
                )
                .cardStyle()
            } else {
                VStack(spacing: 12) {
                    ForEach(viewModel.upcomingRents) { reminder in
                        NavigationLink(value: reminder.property.id) {
                            RentDueRow(reminder: reminder)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
    }

    private var recentSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            sectionHeader("Recently Added", actionTitle: "See All")

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 14) {
                    ForEach(viewModel.recentProperties) { property in
                        NavigationLink(value: property.id) {
                            RecentPropertyCard(property: property)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, Theme.screenPadding)
                .padding(.vertical, 6)
            }
            // Let the cards bleed to the screen edges while keeping the first card aligned.
            .padding(.horizontal, -Theme.screenPadding)
        }
    }

    private func sectionHeader(_ title: String, actionTitle: String?) -> some View {
        HStack {
            Text(title)
                .font(.title3.weight(.bold))
            Spacer()
            if let actionTitle {
                Button(actionTitle, action: onSeeAll)
                    .font(.subheadline.weight(.semibold))
            }
        }
    }
}

// MARK: - Subviews

private struct RentDueRow: View {
    let reminder: DashboardViewModel.RentReminder

    private var urgencyColor: Color {
        reminder.daysAway <= 3 ? OccupancyStatus.noticePeriod.color : Theme.primary
    }

    var body: some View {
        HStack(spacing: 14) {
            VStack(spacing: 2) {
                Text(reminder.dueDate.formatted(.dateTime.month(.abbreviated)).uppercased())
                    .font(.caption2.weight(.bold))
                Text(reminder.dueDate.formatted(.dateTime.day()))
                    .font(.title3.weight(.bold))
            }
            .foregroundStyle(urgencyColor)
            .frame(width: 52, height: 52)
            .background(urgencyColor.opacity(0.12), in: RoundedRectangle(cornerRadius: 14, style: .continuous))

            VStack(alignment: .leading, spacing: 3) {
                Text(reminder.property.name)
                    .font(.headline)
                    .lineLimit(1)
                Text(reminder.property.leaseTag)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }

            Spacer(minLength: 8)

            VStack(alignment: .trailing, spacing: 3) {
                Text(CurrencyFormatter.string(from: reminder.property.monthlyRent))
                    .font(.subheadline.weight(.bold))
                Text(DueDateText.relative(days: reminder.daysAway))
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(urgencyColor)
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity)
        .cardStyle()
    }
}

private struct RecentPropertyCard: View {
    let property: Property

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Color.clear
                .frame(width: 190, height: 104)
                .overlay {
                    Image(property.category.thumbnailName)
                        .resizable()
                        .scaledToFill()
                }
                .clipped()

            VStack(alignment: .leading, spacing: 6) {
                Text(property.name)
                    .font(.subheadline.weight(.bold))
                    .lineLimit(1)
                Text(property.location)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                StatusBadge(status: property.status)
            }
            .frame(width: 190, alignment: .leading)
            .padding(12)
        }
        .frame(width: 190)
        .clipShape(RoundedRectangle(cornerRadius: Theme.cardRadius, style: .continuous))
        .cardStyle()
    }
}
