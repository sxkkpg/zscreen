import SwiftUI

/// Short answers to the problems riders actually run into.
struct HelpView: View {
    @EnvironmentObject var model: AppModel
    @State private var open: L?

    private struct Topic: Identifiable {
        let question: L
        let answer: L
        let icon: String
        let color: Color
        var id: L { question }
    }

    private let topics: [Topic] = [
        Topic(question: .q1, answer: .a1, icon: "antenna.radiowaves.left.and.right", color: .orange),
        Topic(question: .q2, answer: .a2, icon: "qrcode.viewfinder", color: .blue),
        Topic(question: .q3, answer: .a3, icon: "waveform.path.ecg", color: .purple),
        Topic(question: .q4, answer: .a4, icon: "lock.iphone", color: .green),
        Topic(question: .q5, answer: .a5, icon: "rectangle.on.rectangle", color: .teal),
        Topic(question: .q6, answer: .a6, icon: "calendar.badge.clock", color: .red),
        Topic(question: .q7, answer: .a7, icon: "battery.50", color: .yellow),
        Topic(question: .q8, answer: .a8, icon: "lock.shield", color: .gray),
    ]

    var body: some View {
        List {
            Section {
                ForEach(topics) { topic in
                    DisclosureGroup(isExpanded: Binding(get: { open == topic.question },
                                                        set: { open = $0 ? topic.question : nil })) {
                        Text(model.t(topic.answer))
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                            .padding(.vertical, 4)
                    } label: {
                        IconLabel(title: model.t(topic.question), icon: topic.icon, color: topic.color)
                    }
                }
            } footer: {
                Text(model.t(.helpSubtitle))
            }
            Section {
                NavigationLink { LogView() } label: {
                    IconLabel(title: model.t(.log), icon: "doc.text.magnifyingglass", color: .gray)
                }
            }
        }
        .animation(.easeInOut(duration: 0.25), value: open)
        .navigationTitle(model.t(.helpTitle))
        .navigationBarTitleDisplayMode(.inline)
    }
}
