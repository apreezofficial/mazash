import SwiftUI
import SwiftData

/// Accomplivo GoalDetailView-inspired verse detail with theme picker and reflection notes.
struct VerseDetailView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Bindable var item: IdentifiedVerse

    @State private var noteText = ""
    @State private var copied = false

    var body: some View {
        Form {
            Section {
                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        Text(item.category.uppercased())
                            .font(.caption2.weight(.bold))
                            .opacity(0.85)
                        Spacer()
                        Text(item.translation)
                            .font(.caption2.weight(.bold))
                            .padding(.horizontal, 8)
                            .padding(.vertical, 3)
                            .background(Color.white.opacity(0.18), in: Capsule())
                    }
                    Text(item.reference)
                        .font(.title.bold())
                    Text("“\(item.text)”")
                        .font(.body)
                        .lineSpacing(4)
                }
                .foregroundStyle(.white)
                .padding(18)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(MazashTheme.gradient(for: item.themeIndex), in: RoundedRectangle(cornerRadius: 16))
                .listRowInsets(EdgeInsets(top: 8, leading: 0, bottom: 8, trailing: 0))
                .listRowBackground(Color.clear)
            }

            Section("Card theme") {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 10) {
                        ForEach(MazashTheme.verseGradients.indices, id: \.self) { index in
                            Button {
                                item.themeIndex = index
                                try? context.save()
                            } label: {
                                RoundedRectangle(cornerRadius: 10)
                                    .fill(MazashTheme.gradient(for: index))
                                    .frame(width: 48, height: 36)
                                    .overlay {
                                        if item.themeIndex == index {
                                            Image(systemName: "checkmark.circle.fill")
                                                .foregroundStyle(.white)
                                        }
                                    }
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.vertical, 4)
                }
            }

            Section {
                Toggle("Saved to Library", isOn: $item.isSaved)
                Button {
                    UIPasteboard.general.string = "\(item.reference) (\(item.translation)) — \(item.text)"
                    copied = true
                } label: {
                    Label(copied ? "Copied verse" : "Copy verse", systemImage: copied ? "checkmark" : "doc.on.doc")
                }
                ShareLink(item: "\(item.reference) (\(item.translation))\n“\(item.text)”\n— Found with Mazash") {
                    Label("Share verse", systemImage: "square.and.arrow.up")
                }
            }

            if !item.heardSnippet.isEmpty {
                Section("Heard transcript") {
                    Text("“\(item.heardSnippet)”")
                        .foregroundStyle(.secondary)
                    LabeledContent("Match confidence", value: "\(item.confidencePercent)%")
                }
            }

            Section("Reflections & Notes") {
                ForEach(item.notes.sorted { $0.date > $1.date }) { note in
                    VStack(alignment: .leading, spacing: 4) {
                        Text(note.text)
                        Text(note.date.formatted(date: .abbreviated, time: .omitted))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                .onDelete { offsets in
                    let sorted = item.notes.sorted { $0.date > $1.date }
                    let ids = Set(offsets.map { sorted[$0].id })
                    item.notes.removeAll { ids.contains($0.id) }
                    try? context.save()
                }

                TextField("Write a reflection...", text: $noteText, axis: .vertical)
                Button("Save reflection") {
                    let trimmed = noteText.trimmingCharacters(in: .whitespacesAndNewlines)
                    guard !trimmed.isEmpty else { return }
                    item.notes.append(VerseNote(text: trimmed))
                    noteText = ""
                    try? context.save()
                }
                .disabled(noteText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }

            Section {
                Button("Delete from history", role: .destructive) {
                    context.delete(item)
                    try? context.save()
                    dismiss()
                }
            }
        }
        .scrollDismissesKeyboard(.interactively)
        .navigationTitle(item.reference)
        .navigationBarTitleDisplayMode(.inline)
    }
}
