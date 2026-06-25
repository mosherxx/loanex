import SwiftUI
import LoanCalculatorCore
import StoreKit
import UniformTypeIdentifiers
#if canImport(UIKit)
import UIKit
#endif

struct ContentView: View {
    @StateObject private var model = LoanViewModel()
    @State private var showingSettings = false
    @State private var exportURL: ExportURL?
    @State private var showRatePrompt = false
    @State private var draggedSection: DashboardSection?
    @AppStorage("ratePromptState") private var ratePromptState = RatePromptState.pending.rawValue
    @Environment(\.requestReview) private var requestReview

    var body: some View {
        let text = Localizer(language: model.language)
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    TopBar(model: model, text: text, showingSettings: $showingSettings)
                    ForEach(model.sectionOrder) { section in
                        dashboardSection(section, text: text)
                            .opacity(draggedSection == section ? 0.55 : 1)
                            .onDrag {
                                draggedSection = section
                                return NSItemProvider(object: section.rawValue as NSString)
                            }
                            .onDrop(
                                of: [UTType.text],
                                delegate: DashboardSectionDropDelegate(
                                    targetSection: section,
                                    draggedSection: $draggedSection,
                                    model: model
                                )
                            )
                    }
                    Text(text(.disclaimer))
                        .font(.footnote)
                        .foregroundStyle(Theme.muted)
                        .padding(.horizontal)
                }
                .padding(.vertical, 18)
                .frame(maxWidth: 1180)
                .frame(maxWidth: .infinity)
            }
            .background(Theme.background.ignoresSafeArea())
            .navigationTitle("")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .sheet(isPresented: $showingSettings) {
                SettingsView(model: model, text: text, exportURL: $exportURL)
                    .preferredColorScheme(model.appearance.colorScheme)
            }
            #if os(iOS)
            .sheet(item: $exportURL) { item in
                ShareSheet(items: [item.url])
            }
            #endif
            .preferredColorScheme(model.appearance.colorScheme)
            .task {
                await scheduleRatePrompt()
            }
            .alert(text(.rateTitle), isPresented: $showRatePrompt) {
                Button(text(.rateNow)) {
                    ratePromptState = RatePromptState.feedbackSubmitted.rawValue
                    requestReview()
                }
                Button(text(.rateLater), role: .cancel) {
                    ratePromptState = RatePromptState.later.rawValue
                }
                Button(text(.rateNever), role: .destructive) {
                    ratePromptState = RatePromptState.never.rawValue
                }
            } message: {
                Text(text(.rateMessage))
            }
        }
    }

    @ViewBuilder
    private func dashboardSection(_ section: DashboardSection, text: Localizer) -> some View {
        switch section {
        case .basics:
            HeroLoanCard(model: model, text: text)
        case .summary:
            ResultsView(result: model.result, text: text, currency: model.currency)
        case .graphs:
            GraphsView(result: model.result, text: text, currency: model.currency)
        case .schedule:
            ScheduleView(model: model, text: text, currency: model.currency)
        case .prepayments:
            PrepaymentListView(prepayments: $model.input.prepayments, text: text, currency: model.currency)
        case .interestChanges:
            InterestChangeListView(changes: $model.input.interestChanges, text: text)
        }
    }

    private func scheduleRatePrompt() async {
        guard shouldShowRatePrompt else { return }
        try? await Task.sleep(for: .seconds(600))
        guard !Task.isCancelled else { return }
        showRatePrompt = true
    }

    private var shouldShowRatePrompt: Bool {
        if ratePromptState == "rated" { return false }
        return RatePromptState(rawValue: ratePromptState)?.canShowPrompt ?? true
    }
}

private enum RatePromptState: String {
    case pending
    case later
    case feedbackSubmitted
    case never

    var canShowPrompt: Bool {
        switch self {
        case .pending, .later: true
        case .feedbackSubmitted, .never: false
        }
    }
}

private struct DashboardSectionDropDelegate: DropDelegate {
    let targetSection: DashboardSection
    @Binding var draggedSection: DashboardSection?
    let model: LoanViewModel

    func dropEntered(info: DropInfo) {
        guard let draggedSection, draggedSection != targetSection else { return }
        withAnimation(.spring(response: 0.28, dampingFraction: 0.86)) {
            model.moveSection(draggedSection, before: targetSection)
        }
    }

    func dropUpdated(info: DropInfo) -> DropProposal? {
        DropProposal(operation: .move)
    }

    func performDrop(info: DropInfo) -> Bool {
        draggedSection = nil
        return true
    }
}

private extension AppAppearance {
    var colorScheme: ColorScheme? {
        switch self {
        case .system: nil
        case .light: .light
        case .dark: .dark
        }
    }
}

private enum Theme {
    static let background = adaptive(light: Color(red: 243 / 255, green: 247 / 255, blue: 252 / 255), dark: Color(red: 15 / 255, green: 19 / 255, blue: 38 / 255))
    static let panel = adaptive(light: .white, dark: Color(red: 25 / 255, green: 33 / 255, blue: 63 / 255))
    static let panelDeep = adaptive(light: Color(red: 235 / 255, green: 241 / 255, blue: 249 / 255), dark: Color(red: 20 / 255, green: 27 / 255, blue: 52 / 255))
    static let field = adaptive(light: Color(red: 225 / 255, green: 234 / 255, blue: 247 / 255), dark: Color(red: 29 / 255, green: 47 / 255, blue: 84 / 255))
    static let accent = Color(red: 74 / 255, green: 220 / 255, blue: 212 / 255)
    static let cyan = Color(red: 57 / 255, green: 179 / 255, blue: 216 / 255)
    static let purple = Color(red: 82 / 255, green: 103 / 255, blue: 172 / 255)
    static let text = adaptive(light: Color(red: 20 / 255, green: 28 / 255, blue: 50 / 255), dark: .white)
    static let muted = adaptive(light: Color(red: 92 / 255, green: 108 / 255, blue: 140 / 255), dark: Color(red: 145 / 255, green: 162 / 255, blue: 205 / 255))
    static let line = adaptive(light: Color.black.opacity(0.08), dark: Color.white.opacity(0.08))

    private static func adaptive(light: Color, dark: Color) -> Color {
        #if canImport(UIKit)
        Color(UIColor { traits in
            traits.userInterfaceStyle == .dark ? UIColor(dark) : UIColor(light)
        })
        #else
        dark
        #endif
    }
}

private struct TopBar: View {
    @ObservedObject var model: LoanViewModel
    let text: Localizer
    @Binding var showingSettings: Bool

    var body: some View {
        HStack(spacing: 14) {
            VStack(alignment: .leading, spacing: 6) {
                Text(text(.title))
                    .font(.system(size: 34, weight: .bold, design: .rounded))
                    .foregroundStyle(Theme.text)
                Text(text(.subtitle))
                    .font(.callout)
                    .foregroundStyle(Theme.muted)
            }
            Spacer()
            IconButton(systemName: "arrow.counterclockwise", title: text(.reset)) {
                model.reset()
            }
            IconButton(systemName: "gearshape.fill", title: text(.settings)) {
                showingSettings = true
            }
        }
        .padding(.horizontal)
    }
}

private struct HeroLoanCard: View {
    @ObservedObject var model: LoanViewModel
    let text: Localizer

    var body: some View {
        SectionCard(title: text(.basics), icon: "creditcard.fill") {
            ViewThatFits {
                HStack(alignment: .top, spacing: 18) {
                    loanFields
                    LoanRing(remainingDebt: model.trackedRemainingDebt, progress: model.trackedPaidProgress, text: text, currency: model.currency)
                        .frame(width: 260, height: 260)
                }
                VStack(spacing: 18) {
                    LoanRing(remainingDebt: model.trackedRemainingDebt, progress: model.trackedPaidProgress, text: text, currency: model.currency)
                        .frame(height: 240)
                    loanFields
                }
            }
            Button(action: model.calculateMonthlyPayment) {
                Label(text(.calculatePayment), systemImage: "function")
                    .font(.headline)
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(PrimaryButtonStyle())
        }
    }

    private var loanFields: some View {
        VStack(alignment: .leading, spacing: 14) {
            AdaptiveGrid {
                NumberField(text(.loanAmount), value: $model.input.principal, suffix: model.currency.rawValue)
                NumberField(text(.annualRate), value: $model.input.annualRatePercent, suffix: "%")
                IntegerField(text(.termMonths), value: $model.input.durationMonths)
                NumberField(text(.monthlyPayment), value: $model.input.monthlyPayment, suffix: model.currency.rawValue)
                NumberField(text(.initialCosts), value: $model.input.initialCosts, suffix: model.currency.rawValue)
                NumberField(text(.monthlyCosts), value: $model.input.monthlyCosts, suffix: model.currency.rawValue)
            }
            trackingPanel
        }
    }

    private var trackingPanel: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(text(.loanTracking))
                .font(.headline)
                .foregroundStyle(Theme.text)

            DatePicker(text(.paymentStartDate), selection: startDateBinding, displayedComponents: .date)
                .datePickerStyle(.compact)
                .foregroundStyle(Theme.text)
                .frame(maxWidth: .infinity, alignment: .leading)

            Stepper(value: dueDayBinding, in: 1...28) {
                HStack {
                    Text(text(.paymentDueDay))
                        .foregroundStyle(Theme.text)
                    Spacer()
                    Text("\(model.input.paymentDueDay)")
                        .foregroundStyle(Theme.accent)
                        .fontWeight(.bold)
                }
            }

            Toggle(text(.paymentReminder), isOn: reminderBinding)
                .tint(Theme.accent)
                .foregroundStyle(Theme.text)

            if !model.reminderMessage.isEmpty {
                Text(model.reminderMessage)
                    .font(.caption)
                    .foregroundStyle(Theme.muted)
            }
        }
        .padding()
        .background(Theme.panelDeep, in: RoundedRectangle(cornerRadius: 16))
        .overlay(RoundedRectangle(cornerRadius: 16).stroke(Theme.line))
    }

    private var startDateBinding: Binding<Date> {
        Binding {
            model.input.startDate ?? Date()
        } set: { newValue in
            model.input.startDate = newValue
        }
    }

    private var dueDayBinding: Binding<Int> {
        Binding {
            min(max(model.input.paymentDueDay, 1), 28)
        } set: { newValue in
            model.input.paymentDueDay = min(max(newValue, 1), 28)
            if model.input.reminderEnabled {
                Task { await configureReminder() }
            }
        }
    }

    private var reminderBinding: Binding<Bool> {
        Binding {
            model.input.reminderEnabled
        } set: { newValue in
            model.input.reminderEnabled = newValue
            Task { await configureReminder() }
        }
    }

    private func configureReminder() async {
        await model.configurePaymentReminder(
            title: text(.title),
            body: text(.paymentDueBody),
            enabledMessage: text(.reminderScheduled),
            disabledMessage: text(.reminderDisabled),
            deniedMessage: text(.reminderDenied)
        )
    }
}

private struct LoanRing: View {
    let remainingDebt: Double
    let progress: Double
    let text: Localizer
    let currency: AppCurrency

    var body: some View {
        ZStack {
            Circle()
                .stroke(Theme.field, lineWidth: 28)
            Circle()
                .trim(from: 0, to: ringProgress)
                .stroke(
                    AngularGradient(colors: [Theme.accent, Theme.cyan, Theme.purple, Theme.accent], center: .center),
                    style: StrokeStyle(lineWidth: 28, lineCap: .round)
                )
                .rotationEffect(.degrees(-90))
            Circle()
                .fill(Theme.accent.opacity(0.18))
                .frame(width: 152, height: 152)
            VStack(spacing: 8) {
                Text(text(.remainingDebt))
                    .font(.caption)
                    .foregroundStyle(Theme.muted)
                Text(money(remainingDebt, currency))
                    .font(.headline.bold())
                    .foregroundStyle(Theme.text)
                    .minimumScaleFactor(0.7)
                    .lineLimit(1)
                Text(text(.remainingAsOfToday))
                    .font(.caption2)
                    .foregroundStyle(Theme.muted)
            }
            .padding(24)
        }
        .padding(12)
    }

    private var ringProgress: CGFloat {
        let ratio = progress <= 0 ? 0 : min(max(progress, 0.04), 1)
        return CGFloat(ratio)
    }
}

private struct ResultsView: View {
    let result: CalculationResult
    let text: Localizer
    let currency: AppCurrency

    var body: some View {
        SectionCard(title: text(.summary), icon: "chart.pie.fill") {
            ViewThatFits {
                HStack(alignment: .top, spacing: 12) { columns }
                VStack(spacing: 12) { columns }
            }
        }
    }

    @ViewBuilder
    private var columns: some View {
        SummaryColumn(title: text(.baseContract), summary: result.base, text: text, currency: currency)
        SummaryColumn(title: text(.withChanges), summary: result.modified, text: text, currency: currency, highlight: true)
        DifferenceColumn(difference: result.difference, text: text, currency: currency)
    }
}

private struct SummaryColumn: View {
    let title: String
    let summary: Summary
    let text: Localizer
    let currency: AppCurrency
    var highlight = false

    var body: some View {
        VStack(alignment: .leading, spacing: 11) {
            Text(title)
                .font(.headline)
                .foregroundStyle(Theme.text)
            MetricRow(text(.payoffMonths), formatMonths(summary.months))
            MetricRow(text(.interestCosts), money(summary.interestAndCosts, currency))
            MetricRow(text(.otherExpenses), money(summary.otherExpenses, currency))
            MetricRow(text(.investedPrepayment), money(summary.prepaymentInvestment, currency))
            MetricRow(text(.supportAid), money(summary.aid, currency))
            MetricRow(text(.totalPaid), money(summary.totalPaid, currency))
            MetricRow(text(.realAPR), percent(summary.realAPRPercent))
            MetricRow(text(.maxMonthlyPayment), money(summary.maximumMonthlyPayment, currency))
            MetricRow(text(.extraPaid), money(summary.extraPaidOnLoan, currency))
        }
        .padding()
        .frame(maxWidth: .infinity, alignment: .topLeading)
        .background(highlight ? Theme.field : Theme.panelDeep, in: RoundedRectangle(cornerRadius: 16))
    }
}

private struct DifferenceColumn: View {
    let difference: Difference
    let text: Localizer
    let currency: AppCurrency

    var body: some View {
        VStack(alignment: .leading, spacing: 11) {
            Text(text(.difference))
                .font(.headline)
                .foregroundStyle(Theme.text)
            MetricRow(text(.payoffMonths), formatMonths(difference.months))
            MetricRow(text(.interestCosts), money(difference.interestAndCosts, currency))
            MetricRow(text(.otherExpenses), money(difference.otherExpenses, currency))
            MetricRow(text(.investedPrepayment), money(difference.prepaymentInvestment, currency))
            MetricRow(text(.supportAid), money(difference.aid, currency))
            MetricRow(text(.totalPaid), money(difference.totalPaid, currency))
            MetricRow(text(.saved), money(difference.saved, currency), strong: true)
            MetricRow(text(.realAPR), percent(difference.realAPRPercent))
            MetricRow(text(.maxMonthlyPayment), money(difference.maximumMonthlyPayment, currency))
            MetricRow(text(.extraPaid), money(difference.extraPaidOnLoan, currency))
        }
        .padding()
        .frame(maxWidth: .infinity, alignment: .topLeading)
        .background(Theme.accent.opacity(0.18), in: RoundedRectangle(cornerRadius: 16))
    }
}

private struct GraphsView: View {
    let result: CalculationResult
    let text: Localizer
    let currency: AppCurrency

    var body: some View {
        SectionCard(title: text(.graphs), icon: "chart.bar.xaxis") {
            ViewThatFits {
                HStack(alignment: .top, spacing: 16) { graphContent }
                VStack(spacing: 16) { graphContent }
            }
        }
    }

    @ViewBuilder
    private var graphContent: some View {
        BalanceChartView(points: result.balanceByMonth, text: text)
        LoanStructurePieChart(result: result, text: text, currency: currency)
    }
}

private struct BalanceChartView: View {
    let points: [(month: Int, balance: Double)]
    let text: Localizer

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(text(.remainingDebt))
                .font(.headline)
                .foregroundStyle(Theme.text)
            GeometryReader { proxy in
                let maxBalance = max(points.map(\.balance).max() ?? 1, 1)
                let maxMonth = max(points.map(\.month).max() ?? 1, 1)
                ZStack(alignment: .bottomLeading) {
                    gridLines(in: proxy.size)
                    Path { path in
                        for (index, point) in points.enumerated() {
                            let x = proxy.size.width * CGFloat(point.month) / CGFloat(maxMonth)
                            let y = proxy.size.height - (proxy.size.height * CGFloat(point.balance / maxBalance))
                            index == 0 ? path.move(to: CGPoint(x: x, y: y)) : path.addLine(to: CGPoint(x: x, y: y))
                        }
                    }
                    .stroke(Theme.cyan, style: StrokeStyle(lineWidth: 4, lineCap: .round, lineJoin: .round))
                }
            }
            .frame(height: 220)
            HStack {
                Text("0")
                Spacer()
                Text(points.last.map { "\($0.month) \(text(.month).lowercased())" } ?? "")
            }
            .font(.caption)
            .foregroundStyle(Theme.muted)
        }
        .padding()
        .background(Theme.panelDeep, in: RoundedRectangle(cornerRadius: 16))
    }

    private func gridLines(in size: CGSize) -> some View {
        Path { path in
            for index in 1...4 {
                let y = size.height * CGFloat(index) / 5
                path.move(to: CGPoint(x: 0, y: y))
                path.addLine(to: CGPoint(x: size.width, y: y))
            }
        }
        .stroke(Theme.line, style: StrokeStyle(lineWidth: 1, dash: [5, 5]))
    }
}

private struct LoanStructurePieChart: View {
    let result: CalculationResult
    let text: Localizer
    let currency: AppCurrency

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(text(.loanStructure))
                .font(.headline)
                .foregroundStyle(Theme.text)
            ViewThatFits {
                HStack(spacing: 18) {
                    pie
                    legend
                }
                VStack(spacing: 14) {
                    pie
                    legend
                }
            }
        }
        .padding()
        .background(Theme.panelDeep, in: RoundedRectangle(cornerRadius: 16))
    }

    private var pie: some View {
        ZStack {
            if total <= 0 {
                Circle()
                    .fill(Theme.field)
                    .overlay(Circle().stroke(Theme.line))
            } else {
                ForEach(segments) { segment in
                    PieSliceShape(startAngle: .degrees(segment.start), endAngle: .degrees(segment.end))
                        .fill(segment.color)
                }
                Circle()
                    .fill(Theme.panelDeep)
                    .frame(width: 78, height: 78)
            }
        }
        .frame(width: 190, height: 190)
        .accessibilityLabel(text(.loanStructure))
    }

    private var legend: some View {
        VStack(alignment: .leading, spacing: 10) {
            ForEach(items) { item in
                HStack(spacing: 10) {
                    Circle()
                        .fill(item.color)
                        .frame(width: 10, height: 10)
                    Text(item.title)
                        .font(.subheadline)
                        .foregroundStyle(Theme.muted)
                    Spacer(minLength: 12)
                    VStack(alignment: .trailing, spacing: 2) {
                        Text(money(item.value, currency))
                            .font(.subheadline.bold())
                            .foregroundStyle(Theme.text)
                            .lineLimit(1)
                            .minimumScaleFactor(0.7)
                        Text(percentShare(item.value))
                            .font(.caption2)
                            .foregroundStyle(Theme.muted)
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var principal: Double {
        max(result.modified.totalPaid - result.modified.interestAndCosts - result.modified.otherExpenses, 0)
    }

    private var items: [PieItem] {
        [
            PieItem(title: text(.principal), value: principal, color: Theme.accent),
            PieItem(title: text(.interest), value: max(result.modified.interestAndCosts, 0), color: Theme.cyan),
            PieItem(title: text(.otherExpenses), value: max(result.modified.otherExpenses, 0), color: Theme.purple)
        ].filter { $0.value > 0 }
    }

    private var total: Double {
        items.reduce(0) { $0 + $1.value }
    }

    private var segments: [PieSegment] {
        var cursor = -90.0
        return items.map { item in
            let sweep = total > 0 ? item.value / total * 360 : 0
            defer { cursor += sweep }
            return PieSegment(id: item.id, start: cursor, end: cursor + sweep, color: item.color)
        }
    }

    private func percentShare(_ value: Double) -> String {
        guard total > 0 else { return percent(0) }
        return percent(value / total * 100)
    }
}

private struct PieItem: Identifiable {
    let id = UUID()
    let title: String
    let value: Double
    let color: Color
}

private struct PieSegment: Identifiable {
    let id: UUID
    let start: Double
    let end: Double
    let color: Color
}

private struct PieSliceShape: Shape {
    var startAngle: Angle
    var endAngle: Angle

    func path(in rect: CGRect) -> Path {
        let center = CGPoint(x: rect.midX, y: rect.midY)
        let radius = min(rect.width, rect.height) / 2
        var path = Path()
        path.move(to: center)
        path.addArc(center: center, radius: radius, startAngle: startAngle, endAngle: endAngle, clockwise: false)
        path.closeSubpath()
        return path
    }
}

private struct ScheduleView: View {
    @ObservedObject var model: LoanViewModel
    let text: Localizer
    let currency: AppCurrency
    @State private var expandedMonths: Set<Int> = []

    var body: some View {
        SectionCard(title: text(.schedule), icon: "calendar") {
            VStack(spacing: 10) {
                HStack {
                    Text(text(.monthlyPayment))
                    Spacer()
                    Text(text(.endingBalance))
                }
                .font(.caption.bold())
                .foregroundStyle(Theme.muted)

                ScrollView {
                    LazyVStack(spacing: 8) {
                        ForEach(model.result.schedule.filter { $0.kind == .payment }.prefix(1000)) { row in
                            ScheduleRowView(
                                row: row,
                                text: text,
                                currency: currency,
                                isExpanded: expandedMonths.contains(row.month),
                                isFulfilled: model.isPaymentFulfilled(month: row.month),
                                onToggleExpanded: { toggleExpanded(row.month) },
                                onPaymentToggle: { model.togglePaymentFulfilled(month: row.month) }
                            )
                        }
                    }
                    .padding(.vertical, 4)
                }
                .frame(height: 330)
            }
            .padding()
            .background(Theme.panelDeep, in: RoundedRectangle(cornerRadius: 18))
            .overlay(RoundedRectangle(cornerRadius: 18).stroke(Theme.line))
        }
    }

    private func toggleExpanded(_ month: Int) {
        if expandedMonths.contains(month) {
            expandedMonths.remove(month)
        } else {
            expandedMonths.insert(month)
        }
    }
}

private struct ScheduleRowView: View {
    let row: ScheduleRow
    let text: Localizer
    let currency: AppCurrency
    let isExpanded: Bool
    let isFulfilled: Bool
    let onToggleExpanded: () -> Void
    let onPaymentToggle: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Button(action: onToggleExpanded) {
                HStack(spacing: 10) {
                    Image(systemName: isExpanded ? "chevron.down" : "chevron.right")
                        .font(.caption.bold())
                        .foregroundStyle(Theme.accent)
                        .frame(width: 18)
                    Text("\(text(.month)) \(row.month)")
                        .font(.headline)
                        .foregroundStyle(Theme.text)
                    Spacer(minLength: 10)
                    Text(row.endingBalance.map { money($0, currency) } ?? "")
                        .font(.headline)
                        .foregroundStyle(Theme.accent)
                        .lineLimit(1)
                        .minimumScaleFactor(0.72)
                }
            }
            .buttonStyle(.plain)

            if isExpanded {
                ViewThatFits {
                    HStack(spacing: 14) { cells }
                    VStack(alignment: .leading, spacing: 6) { cells }
                }
            }

            Button(isFulfilled ? text(.fulfilled) : text(.pay)) {
                onPaymentToggle()
            }
            .buttonStyle(PaidButtonStyle(isFulfilled: isFulfilled))
        }
        .padding()
        .background(Theme.field.opacity(0.72), in: RoundedRectangle(cornerRadius: 14))
    }

    @ViewBuilder
    private var cells: some View {
        if let opening = row.openingBalance { MiniCell(text(.openingBalance), money(opening, currency)) }
        if let payment = row.payment { MiniCell(text(.monthlyPayment), money(payment, currency)) }
        if let rate = row.annualRatePercent { MiniCell(text(.annualRate), "\(rate.formatted(.number.precision(.fractionLength(2))))%") }
        if let interest = row.interest { MiniCell(text(.interest), money(interest, currency)) }
        if let principal = row.principal { MiniCell(text(.principal), money(principal, currency)) }
        if let paid = row.paidToDate { MiniCell(text(.paidToDate), money(paid, currency)) }
    }
}

private struct PaidButtonStyle: ButtonStyle {
    let isFulfilled: Bool

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.caption.bold())
            .foregroundStyle(isFulfilled ? Theme.muted : Theme.text)
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .frame(maxWidth: .infinity)
            .background(isFulfilled ? Color.gray.opacity(0.22) : Theme.accent.opacity(configuration.isPressed ? 0.55 : 0.32), in: RoundedRectangle(cornerRadius: 10))
            .overlay(RoundedRectangle(cornerRadius: 10).stroke(isFulfilled ? Color.gray.opacity(0.28) : Theme.accent.opacity(0.5)))
    }
}

private struct PrepaymentListView: View {
    @Binding var prepayments: [Prepayment]
    let text: Localizer
    let currency: AppCurrency

    var body: some View {
        SectionCard(title: text(.prepayments), icon: "plus.forwardslash.minus") {
            if prepayments.isEmpty { EmptyState(text(.noPrepayments)) }
            ForEach($prepayments) { $prepayment in
                VStack(alignment: .leading, spacing: 12) {
                    HStack {
                        Text("\(text(.prepayments)) \(prepayment.month == 0 ? "" : "#\(prepayment.month)")")
                            .font(.headline)
                            .foregroundStyle(Theme.text)
                        Spacer()
                        DeleteButton(text: text) { prepayments.removeAll { $0.id == prepayment.id } }
                    }
                    AdaptiveGrid {
                        IntegerField(text(.month), value: $prepayment.month)
                        NumberField(text(.amount), value: $prepayment.amount, suffix: currency.rawValue)
                        NumberField(text(.aid), value: $prepayment.aid, suffix: currency.rawValue)
                        NumberField(text(.prepaymentFee), value: $prepayment.feeRatePercent, suffix: "%")
                        NumberField(text(.contractCost), value: $prepayment.contractChangeCost, suffix: currency.rawValue)
                        NumberField(text(.newPayment), value: $prepayment.newMonthlyPayment, suffix: currency.rawValue)
                    }
                    Picker(text(.reduce), selection: $prepayment.mode) {
                        Text(text(.payment)).tag(ReductionMode.payment)
                        Text(text(.term)).tag(ReductionMode.term)
                    }
                    .pickerStyle(.segmented)
                }
                .padding()
                .background(Theme.panelDeep, in: RoundedRectangle(cornerRadius: 16))
            }
            Button { prepayments.append(Prepayment()) } label: {
                Label(text(.addPrepayment), systemImage: "plus.circle.fill")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(SecondaryButtonStyle())
        }
    }
}

private struct InterestChangeListView: View {
    @Binding var changes: [InterestChange]
    let text: Localizer

    var body: some View {
        SectionCard(title: text(.interestChanges), icon: "percent") {
            if changes.isEmpty { EmptyState(text(.noInterestChanges)) }
            ForEach($changes) { $change in
                VStack(alignment: .leading, spacing: 12) {
                    HStack {
                        Text(text(.interestChanges))
                            .font(.headline)
                            .foregroundStyle(Theme.text)
                        Spacer()
                        DeleteButton(text: text) { changes.removeAll { $0.id == change.id } }
                    }
                    AdaptiveGrid {
                        IntegerField(text(.month), value: $change.month)
                        NumberField(text(.newRate), value: $change.annualRatePercent, suffix: "%")
                    }
                    Picker(text(.reduce), selection: $change.mode) {
                        Text(text(.payment)).tag(ReductionMode.payment)
                        Text(text(.term)).tag(ReductionMode.term)
                    }
                    .pickerStyle(.segmented)
                }
                .padding()
                .background(Theme.panelDeep, in: RoundedRectangle(cornerRadius: 16))
            }
            Button { changes.append(InterestChange()) } label: {
                Label(text(.addInterest), systemImage: "plus.circle.fill")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(SecondaryButtonStyle())
        }
    }
}

private struct SettingsView: View {
    @ObservedObject var model: LoanViewModel
    let text: Localizer
    @Binding var exportURL: ExportURL?
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    @State private var legalDocument: LegalDocument?

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    settingsSection
                    exportSection
                    contactSection
                    legalSection
                    versionFooter
                }
                .padding()
            }
            .background(Theme.background.ignoresSafeArea())
            .navigationTitle(text(.settings))
            .toolbar {
                ToolbarItem(placement: toolbarTrailingPlacement) {
                    Button(text(.done)) { dismiss() }
                        .foregroundStyle(Theme.accent)
                }
            }
            .sheet(item: $legalDocument) { document in
                LegalDocumentView(document: document, text: text)
            }
        }
    }

    private var settingsSection: some View {
        SectionCard(title: text(.settings), icon: "slider.horizontal.3") {
            LabeledContent {
                Picker(text(.language), selection: $model.languageCode) {
                    ForEach(AppLanguage.allCases) { language in
                        Text(language.title).tag(language.rawValue)
                    }
                }
                .pickerStyle(.menu)
                .tint(Theme.accent)
            } label: {
                Text("\(text(.language)):")
                    .foregroundStyle(Theme.text)
            }

            LabeledContent {
                Picker(text(.currency), selection: $model.currencyCode) {
                    ForEach(AppCurrency.allCases) { currency in
                        Text(currency.rawValue).tag(currency.rawValue)
                    }
                }
                .pickerStyle(.menu)
                .tint(Theme.accent)
            } label: {
                Text("\(text(.currency)):")
                    .foregroundStyle(Theme.text)
            }

            LabeledContent {
                Picker(text(.appearance), selection: $model.appearanceCode) {
                    ForEach(AppAppearance.allCases) { appearance in
                        Text(appearance.localizedTitle(text)).tag(appearance.rawValue)
                    }
                }
                .pickerStyle(.menu)
                .tint(Theme.accent)
            } label: {
                Text("\(text(.appearance)):")
                    .foregroundStyle(Theme.text)
            }
        }
        .padding(.horizontal, 0)
    }

    private var exportSection: some View {
        SectionCard(title: text(.export), icon: "square.and.arrow.up.fill") {
            ViewThatFits {
                HStack {
                    exportButtons
                }
                VStack {
                    exportButtons
                }
            }
        }
        .padding(.horizontal, 0)
    }

    @ViewBuilder
    private var exportButtons: some View {
        Group {
            Button(text(.exportPDF)) {
                exportURL = ExportURL(url: ExportService.pdfURL(result: model.result, input: model.input, currency: model.currency, text: text))
            }
            Button(text(.exportXLS)) {
                exportURL = ExportURL(url: ExportService.xlsURL(result: model.result, input: model.input, currency: model.currency, text: text))
            }
        }
        .buttonStyle(PrimaryButtonStyle())
    }

    private var contactSection: some View {
        SectionCard(title: text(.contact), icon: "person.text.rectangle.fill") {
            Button {
                openContactEmail()
            } label: {
                Label("mosherxx@gmail.com", systemImage: "envelope.fill")
                    .font(.headline)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .buttonStyle(SecondaryButtonStyle())
        }
        .padding(.horizontal, 0)
    }

    private var legalSection: some View {
        SectionCard(title: text(.legal), icon: "doc.text.fill") {
            ViewThatFits {
                HStack {
                    legalButtons
                }
                VStack {
                    legalButtons
                }
            }
        }
        .padding(.horizontal, 0)
    }

    @ViewBuilder
    private var legalButtons: some View {
        Group {
            Button(text(.termsOfService)) {
                legalDocument = LegalDocument(title: text(.termsOfService), body: LegalText.terms(email: "mosherxx@gmail.com"))
            }
            Button(text(.privacyStatement)) {
                legalDocument = LegalDocument(title: text(.privacyStatement), body: LegalText.privacy(email: "mosherxx@gmail.com"))
            }
        }
        .buttonStyle(SecondaryButtonStyle())
    }

    private func openContactEmail() {
        guard let url = URL(string: "mailto:mosherxx@gmail.com?subject=Loanex%20Support") else { return }
        openURL(url)
    }

    private var versionFooter: some View {
        Text("\(text(.appVersion)): \(appVersionString)")
            .font(.footnote)
            .foregroundStyle(Theme.muted)
            .frame(maxWidth: .infinity, alignment: .center)
            .padding(.vertical, 8)
    }
}

private extension AppAppearance {
    func localizedTitle(_ text: Localizer) -> String {
        switch self {
        case .system: text(.systemAppearance)
        case .light: text(.lightAppearance)
        case .dark: text(.darkAppearance)
        }
    }
}

private struct LegalDocument: Identifiable {
    let id = UUID()
    let title: String
    let body: String
}

private struct LegalDocumentView: View {
    let document: LegalDocument
    let text: Localizer
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                Text(document.body)
                    .font(.body)
                    .foregroundStyle(Theme.text)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding()
            }
            .background(Theme.background.ignoresSafeArea())
            .navigationTitle(document.title)
            .toolbar {
                ToolbarItem(placement: toolbarTrailingPlacement) {
                    Button(text(.done)) { dismiss() }
                        .foregroundStyle(Theme.accent)
                }
            }
        }
    }
}

private enum LegalText {
    static func terms(email: String) -> String {
        """
        Terms of Service

        Last updated: June 20, 2026

        Loanex is a loan planning and repayment calculator. By using the app, you agree to use it only for lawful, personal, informational, and planning purposes.

        The calculations in Loanex are estimates. They may differ from a bank, lender, broker, notary, tax authority, or other institution's official calculation. Loanex does not provide financial, legal, tax, or investment advice and does not replace professional advice.

        You are responsible for checking all input values, assumptions, interest rates, fees, prepayments, currencies, and exported results before making financial decisions. The developer is not liable for losses, damages, missed savings, incorrect payments, rejected applications, or other consequences resulting from reliance on the app.

        You may not misuse the app, attempt to reverse engineer it except where allowed by law, interfere with its operation, or use it in a way that harms other people or systems.

        The app may be updated, changed, suspended, or discontinued. These terms may also be updated. Continued use of the app after changes means you accept the updated terms.

        Contact: \(email)
        """
    }

    static func privacy(email: String) -> String {
        """
        Privacy Statement

        Last updated: June 20, 2026

        Loanex is designed to calculate loan repayment estimates on your device.

        The app stores calculator preferences and saved loan inputs locally on your device using system storage. This may include language, currency, appearance preference, rate prompt preference, loan amount, interest rate, costs, prepayments, and related calculator values.

        Loanex does not require an account and does not intentionally collect, sell, or share personal data with the developer from inside the app. Exported PDF or XLS files are created locally and shared only when you choose to share them through iOS.

        Apple may process information related to App Store downloads, updates, crash diagnostics, analytics, and review prompts according to Apple's own terms and privacy policies. The developer does not control Apple's processing.

        You can remove locally stored app data by deleting the app from your device. You can also reset calculator inputs inside the app.

        For privacy questions, contact: \(email)
        """
    }
}

private enum ExportService {
    static func pdfURL(result: CalculationResult, input: LoanInput, currency: AppCurrency, text: Localizer) -> URL {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("Loanex-\(Date().timeIntervalSince1970).pdf")
        #if canImport(UIKit)
        let renderer = UIGraphicsPDFRenderer(bounds: CGRect(x: 0, y: 0, width: 595, height: 842))
        try? renderer.writePDF(to: url) { context in
            context.beginPage()
            let title = NSMutableAttributedString(string: "\(text(.title))\n\n", attributes: [.font: UIFont.boldSystemFont(ofSize: 28), .foregroundColor: UIColor.black])
            let body = NSMutableAttributedString(string: exportText(result: result, input: input, currency: currency, text: text), attributes: [.font: UIFont.systemFont(ofSize: 13), .foregroundColor: UIColor.darkGray])
            title.append(body)
            title.draw(in: CGRect(x: 42, y: 42, width: 510, height: 760))
        }
        #else
        try? exportText(result: result, input: input, currency: currency, text: text).write(to: url, atomically: true, encoding: .utf8)
        #endif
        return url
    }

    static func xlsURL(result: CalculationResult, input: LoanInput, currency: AppCurrency, text: Localizer) -> URL {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("Loanex-\(Date().timeIntervalSince1970).xls")
        let rows = result.schedule.filter { $0.kind == .payment }.map { row in
            "<tr><td>\(row.month)</td><td>\(plainMoney(row.openingBalance ?? 0, currency))</td><td>\(plainMoney(row.payment ?? 0, currency))</td><td>\(row.annualRatePercent ?? 0)</td><td>\(plainMoney(row.interest ?? 0, currency))</td><td>\(plainMoney(row.principal ?? 0, currency))</td><td>\(plainMoney(row.endingBalance ?? 0, currency))</td></tr>"
        }.joined()
        let html = """
        <html><head><meta charset="utf-8"></head><body>
        <h1>\(text(.title))</h1>
        <table border="1">
        <tr><th>\(text(.month))</th><th>\(text(.openingBalance))</th><th>\(text(.monthlyPayment))</th><th>\(text(.annualRate))</th><th>\(text(.interest))</th><th>\(text(.principal))</th><th>\(text(.endingBalance))</th></tr>
        \(rows)
        </table></body></html>
        """
        try? html.write(to: url, atomically: true, encoding: .utf8)
        return url
    }

    private static func exportText(result: CalculationResult, input: LoanInput, currency: AppCurrency, text: Localizer) -> String {
        """
        \(text(.loanAmount)): \(money(input.principal, currency))
        \(text(.annualRate)): \(percent(input.annualRatePercent))
        \(text(.termMonths)): \(input.durationMonths)
        \(text(.monthlyPayment)): \(money(input.monthlyPayment, currency))

        \(text(.baseContract))
        \(text(.payoffMonths)): \(formatMonths(result.base.months))
        \(text(.interestCosts)): \(money(result.base.interestAndCosts, currency))
        \(text(.totalPaid)): \(money(result.base.totalPaid, currency))
        \(text(.realAPR)): \(percent(result.base.realAPRPercent))

        \(text(.withChanges))
        \(text(.payoffMonths)): \(formatMonths(result.modified.months))
        \(text(.interestCosts)): \(money(result.modified.interestAndCosts, currency))
        \(text(.otherExpenses)): \(money(result.modified.otherExpenses, currency))
        \(text(.totalPaid)): \(money(result.modified.totalPaid, currency))
        \(text(.saved)): \(money(result.difference.saved, currency))

        \(text(.disclaimer))
        """
    }
}

private struct SectionCard<Content: View>: View {
    let title: String
    var icon: String
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Label(title, systemImage: icon)
                    .font(.title3.bold())
                    .foregroundStyle(Theme.text)
                Spacer()
            }
            content
        }
        .padding()
        .background(Theme.panel, in: RoundedRectangle(cornerRadius: 22))
        .overlay(RoundedRectangle(cornerRadius: 22).stroke(Theme.line))
        .padding(.horizontal)
    }
}

private struct AdaptiveGrid<Content: View>: View {
    @ViewBuilder var content: Content

    var body: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 240), spacing: 12)], spacing: 12) {
            content
        }
    }
}

private struct NumberField: View {
    let title: String
    @Binding var value: Double
    var suffix: String

    init(_ title: String, value: Binding<Double>, suffix: String = "") {
        self.title = title
        self._value = value
        self.suffix = suffix
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title)
                .font(.caption)
                .foregroundStyle(Theme.muted)
            HStack {
                TextField(title, value: $value, format: .number.precision(.fractionLength(0...3)))
                    #if os(iOS)
                    .keyboardType(.decimalPad)
                    #endif
                    .foregroundStyle(Theme.text)
                    .textFieldStyle(.plain)
                    .frame(maxWidth: .infinity)
                if !suffix.isEmpty {
                    Text(suffix)
                        .foregroundStyle(Theme.muted)
                        .font(.subheadline)
                        .frame(width: 46, alignment: .trailing)
                }
            }
            .fieldBox()
        }
        .frame(maxWidth: .infinity, minHeight: 78, alignment: .topLeading)
    }
}

private struct IntegerField: View {
    let title: String
    @Binding var value: Int

    init(_ title: String, value: Binding<Int>) {
        self.title = title
        self._value = value
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title)
                .font(.caption)
                .foregroundStyle(Theme.muted)
            TextField(title, value: $value, format: .number)
                #if os(iOS)
                .keyboardType(.numberPad)
                #endif
                .foregroundStyle(Theme.text)
                .textFieldStyle(.plain)
                .fieldBox()
        }
        .frame(maxWidth: .infinity, minHeight: 78, alignment: .topLeading)
    }
}

private struct NumberlessTextField: View {
    let title: String
    @Binding var text: String

    init(_ title: String, text: Binding<String>) {
        self.title = title
        self._text = text
    }

    var body: some View {
        TextField(title, text: $text)
            .textContentType(title.lowercased().contains("mail") ? .emailAddress : .name)
            .textFieldStyle(DarkTextFieldStyle())
    }
}

private struct DarkTextFieldStyle: TextFieldStyle {
    func _body(configuration: TextField<Self._Label>) -> some View {
        configuration
            .padding(.horizontal, 14)
            .padding(.vertical, 12)
            .frame(minHeight: 48)
            .background(Theme.field, in: RoundedRectangle(cornerRadius: 12))
            .overlay(RoundedRectangle(cornerRadius: 12).stroke(Theme.line))
            .foregroundStyle(Theme.text)
    }
}

private struct FieldBoxModifier: ViewModifier {
    func body(content: Content) -> some View {
        content
            .padding(.horizontal, 14)
            .padding(.vertical, 12)
            .frame(maxWidth: .infinity, minHeight: 48, alignment: .leading)
            .background(Theme.field, in: RoundedRectangle(cornerRadius: 12))
            .overlay(RoundedRectangle(cornerRadius: 12).stroke(Theme.line))
    }
}

private extension View {
    func fieldBox() -> some View {
        modifier(FieldBoxModifier())
    }
}

private struct MetricRow: View {
    let label: String
    let value: String
    var strong = false

    init(_ label: String, _ value: String, strong: Bool = false) {
        self.label = label
        self.value = value
        self.strong = strong
    }

    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            Text(label)
                .foregroundStyle(Theme.muted)
            Spacer(minLength: 12)
            Text(value)
                .foregroundStyle(strong ? Theme.accent : Theme.text)
                .fontWeight(strong ? .bold : .regular)
                .multilineTextAlignment(.trailing)
                .lineLimit(2)
                .minimumScaleFactor(0.72)
        }
        .font(.subheadline)
    }
}

private struct MiniCell: View {
    let label: String
    let value: String

    init(_ label: String, _ value: String) {
        self.label = label
        self.value = value
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label)
                .font(.caption2)
                .foregroundStyle(Theme.muted)
            Text(value)
                .font(.caption)
                .fontWeight(.medium)
                .foregroundStyle(Theme.text)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

private struct EmptyState: View {
    let title: String

    init(_ title: String) {
        self.title = title
    }

    var body: some View {
        Text(title)
            .font(.callout)
            .foregroundStyle(Theme.muted)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding()
            .background(Theme.panelDeep, in: RoundedRectangle(cornerRadius: 14))
    }
}

private struct IconButton: View {
    let systemName: String
    let title: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.headline)
                .foregroundStyle(Theme.accent)
                .frame(width: 46, height: 46)
                .background(Theme.field, in: RoundedRectangle(cornerRadius: 14))
        }
        .accessibilityLabel(title)
    }
}

private struct DeleteButton: View {
    let text: Localizer
    let action: () -> Void

    var body: some View {
        Button(role: .destructive, action: action) {
            Label(text(.delete), systemImage: "trash")
                .labelStyle(.iconOnly)
                .foregroundStyle(.red)
        }
        .buttonStyle(.borderless)
    }
}

private struct PrimaryButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .padding(.horizontal, 16)
            .padding(.vertical, 13)
            .foregroundStyle(Theme.background)
            .background(Theme.accent.opacity(configuration.isPressed ? 0.72 : 1), in: RoundedRectangle(cornerRadius: 14))
    }
}

private struct SecondaryButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .padding(.horizontal, 14)
            .padding(.vertical, 11)
            .foregroundStyle(Theme.text)
            .background(Theme.field.opacity(configuration.isPressed ? 0.65 : 1), in: RoundedRectangle(cornerRadius: 14))
    }
}

struct ExportURL: Identifiable {
    let url: URL
    var id: String { url.absoluteString }
}

#if os(iOS)
private struct ShareSheet: UIViewControllerRepresentable {
    let items: [Any]

    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: items, applicationActivities: nil)
    }

    func updateUIViewController(_ uiViewController: UIActivityViewController, context: Context) {}
}
#endif

private func money(_ value: Double, _ currency: AppCurrency) -> String {
    value.formatted(.currency(code: currency.rawValue).precision(.fractionLength(currency == .huf || currency == .jpy ? 0 : 2)))
}

private func plainMoney(_ value: Double, _ currency: AppCurrency) -> String {
    "\(value.formatted(.number.precision(.fractionLength(currency == .huf || currency == .jpy ? 0 : 2)))) \(currency.rawValue)"
}

private func percent(_ value: Double) -> String {
    "\(value.formatted(.number.precision(.fractionLength(3))))%"
}

private func formatMonths(_ value: Int) -> String {
    "\(value) (\(value / 12)y \(value % 12)m)"
}

private var appVersionString: String {
    let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.0"
    let build = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "1"
    return "\(version) (\(build))"
}

private var toolbarTrailingPlacement: ToolbarItemPlacement {
    #if os(iOS)
    .topBarTrailing
    #else
    .automatic
    #endif
}
