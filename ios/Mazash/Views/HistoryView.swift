import SwiftUI
import SwiftData
import Charts

struct HistoryView: View {
    @Environment(\.modelContext) private var context
    @Query(sort: \IdentifiedVerse.identifiedAt, order: .reverse) private var history: [IdentifiedVerse]

    private var dailyCounts: [MazashStats.DailyCount] {
        MazashStats.dailyCounts(history.map(\.identifiedAt))
    }

    private var weekTotal: Int {
        dailyCounts.reduce(0) { $0 + $1.count }
    }

    private var streak: Int {
        MazashStats.currentStreak(history.map(\.identifiedAt))
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    // Accomplivo TodayView-inspired light hero summary card
                    VStack(alignment: .leading, spacing: 12) {
                        Text(Date.now.formatted(.dateTime.weekday(.wide).month().day()))
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                        Text("Scripture found, remembered.")
                            .font(.largeTitle.bold())
                        ProgressView(value: Double(min(weekTotal, 10)), total: 10.0)
                            .tint(MazashTheme.accent)
                        Text("\(weekTotal) verses identified in the last 7 days · \(history.count) total")
                            .font(.caption)
                    }
                    .padding(22)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .foregroundStyle(.black)
                    .background(MazashTheme.heroCard, in: RoundedRectangle(cornerRadius: 24))

                    // Accomplivo TodayView-inspired 7-day bar chart card
                    if !history.isEmpty {
                        VStack(alignment: .leading, spacing: 8) {
                            HStack {
                                Text("Last 7 days")
                                    .font(.title3.bold())
                                Spacer()
                                if streak > 0 {
                                    Label("\(streak)d streak", systemImage: "flame.fill")
                                        .font(.subheadline.bold())
                                        .foregroundStyle(.orange)
                                }
                            }
                            Chart(dailyCounts) { item in
                                BarMark(
                                    x: .value("Day", item.day, unit: .day),
                                    y: .value("Found", item.count)
                                )
                                .foregroundStyle(MazashTheme.accent)
                                .cornerRadius(6)
                            }
                            .chartYScale(domain: 0...max(dailyCounts.map(\.count).max() ?? 1, 3))
                            .chartXAxis {
                                AxisMarks(values: .stride(by: .day)) { _ in
                                    AxisValueLabel(format: .dateTime.weekday(.narrow))
                                }
                            }
                            .frame(height: 120)
                        }
                        .padding(16)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(MazashTheme.card, in: RoundedRectangle(cornerRadius: 16))
                    }

                    // Chronological history list
                    VStack(alignment: .leading, spacing: 12) {
                        Text("Your identifications")
                            .font(.title3.bold())

                        if history.isEmpty {
                            ContentUnavailableView(
                                "No verses yet",
                                systemImage: "waveform",
                                description: Text("Tap the Mazash orb on the Listen tab to identify your first Bible verse.")
                            )
                            .padding(.top, 20)
                        } else {
                            ForEach(history) { item in
                                NavigationLink {
                                    VerseDetailView(item: item)
                                } label: {
                                    IdentifiedVerseRow(item: item)
                                }
                                .buttonStyle(.plain)
                                .contextMenu {
                                    Button(item.isSaved ? "Remove from Saved" : "Save Verse") {
                                        item.isSaved.toggle()
                                        try? context.save()
                                    }
                                    Button("Delete", role: .destructive) {
                                        context.delete(item)
                                        try? context.save()
                                    }
                                }
                            }
                        }
                    }
                }
                .padding(20)
            }
            .background(MazashTheme.canvas)
            .navigationTitle("History")
        }
    }
}

struct IdentifiedVerseRow: View {
    let item: IdentifiedVerse

    var body: some View {
        HStack(spacing: 14) {
            RoundedRectangle(cornerRadius: 12)
                .fill(MazashTheme.gradient(for: item.themeIndex))
                .frame(width: 44, height: 44)
                .overlay {
                    Image(systemName: item.isSaved ? "bookmark.fill" : "book.closed.fill")
                        .font(.subheadline.bold())
                        .foregroundStyle(.white)
                }

            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Text(item.reference)
                        .font(.headline)
                    Spacer()
                    Text("\(item.confidencePercent)%")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(MazashTheme.accent)
                }
                Text(item.text)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
                Text(item.identifiedAt.formatted(date: .abbreviated, time: .shortened))
                    .font(.caption2)
                    .foregroundStyle(.tertiary)
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(MazashTheme.card, in: RoundedRectangle(cornerRadius: 16))
    }
}
