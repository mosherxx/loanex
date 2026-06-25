import SwiftUI
import LoanCalculatorCore
import UserNotifications

@main
struct LoanexApp: App {
    var body: some Scene {
        WindowGroup {
            ContentView()
        }
    }
}

@MainActor
final class LoanViewModel: ObservableObject {
    @AppStorage("loanInputJSON") private var savedInput = ""
    @AppStorage("languageCode") var languageCode = AppLanguage.english.rawValue
    @AppStorage("currencyCode") var currencyCode = AppCurrency.huf.rawValue
    @AppStorage("appearanceCode") var appearanceCode = AppAppearance.system.rawValue
    @AppStorage("fulfilledPaymentMonthsJSON") private var savedFulfilledPaymentMonths = ""
    @AppStorage("dashboardSectionOrderJSON") private var savedDashboardSectionOrder = ""

    @Published var input: LoanInput {
        didSet { save() }
    }
    @Published private(set) var fulfilledPaymentMonths: Set<Int> = [] {
        didSet { saveFulfilledPaymentMonths() }
    }
    @Published var sectionOrder: [DashboardSection] = DashboardSection.allCases {
        didSet { saveDashboardSectionOrder() }
    }
    @Published var reminderMessage = ""

    init() {
        let storedInput = UserDefaults.standard.string(forKey: "loanInputJSON") ?? ""
        if
            let data = storedInput.data(using: .utf8),
            let decoded = try? JSONDecoder().decode(LoanInput.self, from: data)
        {
            input = decoded
        } else {
            input = LoanInput()
        }

        if
            let data = (UserDefaults.standard.string(forKey: "fulfilledPaymentMonthsJSON") ?? "").data(using: .utf8),
            let decoded = try? JSONDecoder().decode(Set<Int>.self, from: data)
        {
            fulfilledPaymentMonths = decoded
        }

        if
            let data = (UserDefaults.standard.string(forKey: "dashboardSectionOrderJSON") ?? "").data(using: .utf8),
            let decoded = try? JSONDecoder().decode([DashboardSection].self, from: data),
            !decoded.isEmpty
        {
            sectionOrder = Self.normalizedSectionOrder(decoded)
        }
    }

    var language: AppLanguage {
        get { AppLanguage(rawValue: languageCode) ?? .english }
        set { languageCode = newValue.rawValue }
    }

    var currency: AppCurrency {
        get { AppCurrency(rawValue: currencyCode) ?? .huf }
        set { currencyCode = newValue.rawValue }
    }

    var appearance: AppAppearance {
        get { AppAppearance(rawValue: appearanceCode) ?? .system }
        set { appearanceCode = newValue.rawValue }
    }

    var result: CalculationResult {
        LoanCalculator.calculate(input)
    }

    var elapsedPaymentMonths: Int {
        guard let startDate = input.startDate else { return 0 }
        let calendar = Calendar.current
        let start = calendar.startOfDay(for: startDate)
        let today = calendar.startOfDay(for: Date())
        guard today >= start else { return 0 }
        let months = calendar.dateComponents([.month], from: start, to: today).month ?? 0
        return min(max(months, 0), max(input.durationMonths, 0))
    }

    var trackedRemainingDebt: Double {
        guard input.principal > 0 else { return 0 }
        let actualPaidMonths = continuousFulfilledPaymentMonths
        let paidMonths = actualPaidMonths > 0 ? actualPaidMonths : elapsedPaymentMonths
        guard paidMonths > 0 else { return input.principal }
        let balance = result.schedule
            .filter { $0.kind == .payment && $0.month <= paidMonths }
            .last?
            .endingBalance
        return max(balance ?? input.principal, 0)
    }

    var trackedPaidProgress: Double {
        guard input.principal > 0 else { return 0 }
        return min(max((input.principal - trackedRemainingDebt) / input.principal, 0), 1)
    }

    var continuousFulfilledPaymentMonths: Int {
        var month = 1
        while fulfilledPaymentMonths.contains(month) {
            month += 1
        }
        return month - 1
    }

    func calculateMonthlyPayment() {
        input.monthlyPayment = LoanCalculator.monthlyPayment(
            principal: input.principal,
            monthlyRate: input.annualRatePercent / 1200,
            months: max(input.durationMonths, 1)
        )
    }

    func reset() {
        let fresh = LoanInput(
            principal: 0,
            annualRatePercent: 0,
            durationMonths: 0,
            monthlyPayment: 0,
            initialCosts: 0,
            monthlyCosts: 0,
            startDate: nil,
            paymentDueDay: 1,
            reminderEnabled: false,
            prepayments: [],
            interestChanges: []
        )
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: [Self.paymentReminderID])
        UserDefaults.standard.removeObject(forKey: "loanInputJSON")
        UserDefaults.standard.removeObject(forKey: "fulfilledPaymentMonthsJSON")
        input = fresh
        fulfilledPaymentMonths = []
        save()
        reminderMessage = ""
        objectWillChange.send()
    }

    func markPaymentFulfilled(month: Int) {
        guard month > 0 else { return }
        fulfilledPaymentMonths.insert(month)
    }

    func togglePaymentFulfilled(month: Int) {
        guard month > 0 else { return }
        if fulfilledPaymentMonths.contains(month) {
            fulfilledPaymentMonths.remove(month)
        } else {
            fulfilledPaymentMonths.insert(month)
        }
    }

    func isPaymentFulfilled(month: Int) -> Bool {
        fulfilledPaymentMonths.contains(month)
    }

    func moveSection(_ movingSection: DashboardSection, before targetSection: DashboardSection) {
        guard movingSection != targetSection,
              let fromIndex = sectionOrder.firstIndex(of: movingSection),
              let targetIndex = sectionOrder.firstIndex(of: targetSection)
        else { return }

        var updatedOrder = sectionOrder
        let section = updatedOrder.remove(at: fromIndex)
        let insertionIndex = min(targetIndex, updatedOrder.count)
        updatedOrder.insert(section, at: insertionIndex)
        sectionOrder = updatedOrder
    }

    func configurePaymentReminder(title: String, body: String, enabledMessage: String, disabledMessage: String, deniedMessage: String) async {
        let center = UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(withIdentifiers: [Self.paymentReminderID])

        guard input.reminderEnabled else {
            reminderMessage = disabledMessage
            return
        }

        do {
            let granted = try await center.requestAuthorization(options: [.alert, .sound, .badge])
            guard granted else {
                input.reminderEnabled = false
                reminderMessage = deniedMessage
                return
            }

            let content = UNMutableNotificationContent()
            content.title = title
            content.body = body
            content.sound = .default

            var components = DateComponents()
            components.day = min(max(input.paymentDueDay, 1), 28)
            components.hour = 9
            components.minute = 0

            let trigger = UNCalendarNotificationTrigger(dateMatching: components, repeats: true)
            let request = UNNotificationRequest(identifier: Self.paymentReminderID, content: content, trigger: trigger)
            try await center.add(request)
            reminderMessage = enabledMessage
        } catch {
            input.reminderEnabled = false
            reminderMessage = deniedMessage
        }
    }

    private func save() {
        guard let data = try? JSONEncoder().encode(input) else { return }
        savedInput = String(decoding: data, as: UTF8.self)
    }

    private func saveFulfilledPaymentMonths() {
        guard let data = try? JSONEncoder().encode(fulfilledPaymentMonths) else { return }
        savedFulfilledPaymentMonths = String(decoding: data, as: UTF8.self)
    }

    private func saveDashboardSectionOrder() {
        guard let data = try? JSONEncoder().encode(sectionOrder) else { return }
        savedDashboardSectionOrder = String(decoding: data, as: UTF8.self)
    }

    private static func normalizedSectionOrder(_ decoded: [DashboardSection]) -> [DashboardSection] {
        var seen = Set<DashboardSection>()
        let uniqueDecoded = decoded.filter { section in
            guard !seen.contains(section) else { return false }
            seen.insert(section)
            return true
        }
        let missing = DashboardSection.allCases.filter { !seen.contains($0) }
        return uniqueDecoded + missing
    }

    private static let paymentReminderID = "loan-plan-payment-due"
}

enum DashboardSection: String, CaseIterable, Identifiable, Codable, Hashable {
    case basics
    case summary
    case graphs
    case schedule
    case prepayments
    case interestChanges

    var id: String { rawValue }
}

enum AppCurrency: String, CaseIterable, Identifiable, Codable {
    case huf = "HUF"
    case usd = "USD"
    case eur = "EUR"
    case gbp = "GBP"
    case chy = "CHY"
    case jpy = "JPY"
    case chf = "CHF"
    case cad = "CAD"
    case aud = "AUD"

    var id: String { rawValue }
}

enum AppLanguage: String, CaseIterable, Identifiable {
    case english = "en"
    case hungarian = "hu"
    case german = "de"
    case spanish = "es"
    case italian = "it"
    case french = "fr"

    var id: String { rawValue }

    var title: String {
        switch self {
        case .english: "English"
        case .hungarian: "Magyar"
        case .german: "Deutsch"
        case .spanish: "Español"
        case .italian: "Italiano"
        case .french: "Français"
        }
    }
}

enum AppAppearance: String, CaseIterable, Identifiable {
    case system
    case light
    case dark

    var id: String { rawValue }
}

enum CopyKey: String {
    case title, subtitle, basics, loanAmount, annualRate, termMonths, monthlyPayment, calculatePayment
    case initialCosts, monthlyCosts, prepayments, addPrepayment, noPrepayments, month, amount, aid
    case prepaymentFee, contractCost, newPayment, reduce, payment, term, interestChanges, addInterest
    case noInterestChanges, newRate, summary, baseContract, withChanges, difference, payoffMonths
    case interestCosts, otherExpenses, investedPrepayment, supportAid, totalPaid, saved, realAPR
    case maxMonthlyPayment, extraPaid, schedule, balance, openingBalance, interest, principal
    case paidToDate, endingBalance, reset, language, disclaimer, chart, delete, scenario
    case settings, currency, export, exportPDF, exportXLS, graphs, paymentSplit, remainingDebt
    case appearance, systemAppearance, lightAppearance, darkAppearance
    case contact, appVersion
    case termsOfService, privacyStatement, legal, done
    case rateTitle, rateMessage, rateNow, rateLater, rateNever
    case loanTracking, paymentStartDate, paymentDueDay, paymentReminder, reminderScheduled
    case reminderDisabled, reminderDenied, paymentDueBody, remainingAsOfToday, loanStructure
    case pay, fulfilled
}

struct Localizer {
    var language: AppLanguage

    func callAsFunction(_ key: CopyKey) -> String {
        switch language {
        case .english:
            english[key] ?? key.rawValue
        case .hungarian:
            hungarian[key] ?? english[key] ?? key.rawValue
        case .german:
            german[key] ?? english[key] ?? key.rawValue
        case .spanish:
            spanish[key] ?? english[key] ?? key.rawValue
        case .italian:
            italian[key] ?? english[key] ?? key.rawValue
        case .french:
            french[key] ?? english[key] ?? key.rawValue
        }
    }

    private let english: [CopyKey: String] = [
        .title: "Loanex",
        .subtitle: "Annuity, prepayment, APR and total cost calculator",
        .basics: "Loan",
        .loanAmount: "Loan amount",
        .annualRate: "Annual interest",
        .termMonths: "Term in months",
        .monthlyPayment: "Monthly payment",
        .calculatePayment: "Calculate payment",
        .initialCosts: "Initial costs",
        .monthlyCosts: "Monthly costs",
        .prepayments: "Prepayments",
        .addPrepayment: "Add prepayment",
        .noPrepayments: "No prepayments added",
        .month: "Month",
        .amount: "Amount",
        .aid: "Aid",
        .prepaymentFee: "Prepayment fee",
        .contractCost: "Contract change cost",
        .newPayment: "New monthly payment",
        .reduce: "Reduce",
        .payment: "Payment",
        .term: "Term",
        .interestChanges: "Interest changes",
        .addInterest: "Add rate change",
        .noInterestChanges: "No interest changes added",
        .newRate: "New annual rate",
        .summary: "Summary",
        .baseContract: "Base",
        .withChanges: "Modified",
        .difference: "Difference",
        .payoffMonths: "Payoff months",
        .interestCosts: "Interest and costs",
        .otherExpenses: "Other expenses",
        .investedPrepayment: "Prepayment investment",
        .supportAid: "Aid",
        .totalPaid: "Total paid",
        .saved: "Saved",
        .realAPR: "Real APR",
        .maxMonthlyPayment: "Largest monthly payment",
        .extraPaid: "Extra paid on loan",
        .schedule: "Schedule",
        .balance: "Balance",
        .openingBalance: "Opening balance",
        .interest: "Interest",
        .principal: "Principal",
        .paidToDate: "Paid to date",
        .endingBalance: "Ending balance",
        .reset: "Reset",
        .language: "Language",
        .disclaimer: "Informational estimate only. A bank's contractual calculation may differ.",
        .chart: "Balance chart",
        .delete: "Delete",
        .scenario: "Scenario",
        .settings: "Settings",
        .currency: "Currency",
        .export: "Export",
        .exportPDF: "Export PDF",
        .exportXLS: "Export XLS",
        .graphs: "Graphs",
        .paymentSplit: "Payment split",
        .remainingDebt: "Remaining debt",
        .loanTracking: "Loan tracking",
        .paymentStartDate: "Payment start date",
        .paymentDueDay: "Payment due day",
        .paymentReminder: "Payment reminder",
        .reminderScheduled: "Monthly reminder scheduled",
        .reminderDisabled: "Payment reminder turned off",
        .reminderDenied: "Notifications are not enabled",
        .paymentDueBody: "Your loan payment is due.",
        .remainingAsOfToday: "As of today",
        .loanStructure: "Loan structure",
        .pay: "Pay",
        .fulfilled: "Fulfilled",
        .appearance: "Appearance",
        .systemAppearance: "System",
        .lightAppearance: "Light",
        .darkAppearance: "Dark",
        .contact: "Contact",
        .appVersion: "App version",
        .termsOfService: "Terms of Service",
        .privacyStatement: "Privacy Statement",
        .legal: "Legal",
        .done: "Done",
        .rateTitle: "Rate Loanex",
        .rateMessage: "If Loanex is useful, please rate it in the App Store. Your stars help other people find the app.",
        .rateNow: "Rate now",
        .rateLater: "Later",
        .rateNever: "No thanks"
    ]

    private let hungarian: [CopyKey: String] = [
        .title: "Loanex",
        .subtitle: "Annuitás, előtörlesztés, THM és teljes költség kalkulátor",
        .basics: "Hitel",
        .loanAmount: "Hitel összege",
        .annualRate: "Éves kamat",
        .termMonths: "Futamidő hónapban",
        .monthlyPayment: "Törlesztő",
        .calculatePayment: "Törlesztő számítása",
        .initialCosts: "Kezdő költségek",
        .monthlyCosts: "Havi költségek",
        .prepayments: "Előtörlesztések",
        .addPrepayment: "Előtörlesztés hozzáadása",
        .noPrepayments: "Nincs előtörlesztés",
        .month: "Hónap",
        .amount: "Összeg",
        .aid: "Támogatás",
        .prepaymentFee: "Előtörlesztési díj",
        .contractCost: "Szerződésmódosítási költség",
        .newPayment: "Új havi törlesztő",
        .reduce: "Mi csökkenjen?",
        .payment: "Törlesztő",
        .term: "Futamidő",
        .interestChanges: "Kamatváltozások",
        .addInterest: "Kamatváltozás hozzáadása",
        .noInterestChanges: "Nincs kamatváltozás",
        .newRate: "Új éves kamat",
        .summary: "Összegzés",
        .baseContract: "Alap",
        .withChanges: "Módosított",
        .difference: "Eltérés",
        .payoffMonths: "Törlesztés hónapjai",
        .interestCosts: "Kamatok és költségek",
        .otherExpenses: "Egyéb kiadások",
        .investedPrepayment: "Előtörlesztésbe fektetett",
        .supportAid: "Támogatások",
        .totalPaid: "Összesen fizetett",
        .saved: "Összesen spórolt",
        .realAPR: "Valós THM",
        .maxMonthlyPayment: "Legnagyobb havi törlesztő",
        .extraPaid: "Hitelre pluszban fizetett",
        .schedule: "Ütemezés",
        .balance: "Egyenleg",
        .openingBalance: "Hó eleji egyenleg",
        .interest: "Kamat",
        .principal: "Tőke",
        .paidToDate: "Eddig fizetett",
        .endingBalance: "Hó végi egyenleg",
        .reset: "Visszaállítás",
        .language: "Nyelv",
        .disclaimer: "Tájékoztató jellegű becslés. A bank szerződéses számítása eltérhet.",
        .chart: "Egyenleg grafikon",
        .delete: "Törlés",
        .scenario: "Forgatókönyv",
        .settings: "Beállítások",
        .currency: "Pénznem",
        .export: "Export",
        .exportPDF: "PDF export",
        .exportXLS: "XLS export",
        .graphs: "Grafikonok",
        .paymentSplit: "Fizetés bontása",
        .remainingDebt: "Tőketartozás",
        .loanTracking: "Hitelkövetés",
        .paymentStartDate: "Törlesztés kezdete",
        .paymentDueDay: "Fizetési határnap",
        .paymentReminder: "Törlesztési emlékeztető",
        .reminderScheduled: "Havi emlékeztető beállítva",
        .reminderDisabled: "Emlékeztető kikapcsolva",
        .reminderDenied: "Az értesítések nincsenek engedélyezve",
        .paymentDueBody: "Esedékes a hiteltörlesztés.",
        .remainingAsOfToday: "Mai állapot",
        .loanStructure: "Hitel szerkezete",
        .pay: "Fizetés",
        .fulfilled: "Teljesítve",
        .appearance: "Megjelenés",
        .systemAppearance: "Rendszer",
        .lightAppearance: "Világos",
        .darkAppearance: "Sötét",
        .contact: "Kapcsolat",
        .appVersion: "App verzió",
        .termsOfService: "Felhasználási feltételek",
        .privacyStatement: "Adatvédelmi nyilatkozat",
        .legal: "Jogi információk",
        .done: "Kész",
        .rateTitle: "Értékeld a Loanex appot",
        .rateMessage: "Ha hasznos a Loanex, kérlek értékeld az App Store-ban. A csillagok segítenek, hogy mások is megtalálják.",
        .rateNow: "Értékelem",
        .rateLater: "Később",
        .rateNever: "Nem kérem"
    ]

    private let german: [CopyKey: String] = [
        .title: "Loanex",
        .subtitle: "Annuität, Sondertilgung, effektiver Zins und Gesamtkosten",
        .basics: "Kredit",
        .loanAmount: "Kreditbetrag",
        .annualRate: "Jahreszins",
        .termMonths: "Laufzeit in Monaten",
        .monthlyPayment: "Monatsrate",
        .calculatePayment: "Rate berechnen",
        .initialCosts: "Anfangskosten",
        .monthlyCosts: "Monatliche Kosten",
        .prepayments: "Sondertilgungen",
        .addPrepayment: "Sondertilgung hinzufügen",
        .noPrepayments: "Keine Sondertilgungen",
        .month: "Monat",
        .amount: "Betrag",
        .aid: "Zuschuss",
        .prepaymentFee: "Sondertilgungsgebühr",
        .contractCost: "Vertragsänderungskosten",
        .newPayment: "Neue Monatsrate",
        .reduce: "Reduzieren",
        .payment: "Rate",
        .term: "Laufzeit",
        .interestChanges: "Zinsänderungen",
        .addInterest: "Zinsänderung hinzufügen",
        .noInterestChanges: "Keine Zinsänderungen",
        .newRate: "Neuer Jahreszins",
        .summary: "Zusammenfassung",
        .baseContract: "Basis",
        .withChanges: "Geändert",
        .difference: "Differenz",
        .payoffMonths: "Tilgungsmonate",
        .interestCosts: "Zinsen und Kosten",
        .otherExpenses: "Weitere Ausgaben",
        .investedPrepayment: "Investierte Sondertilgung",
        .supportAid: "Zuschüsse",
        .totalPaid: "Insgesamt gezahlt",
        .saved: "Gespart",
        .realAPR: "Effektiver Zins",
        .maxMonthlyPayment: "Höchste Monatsrate",
        .extraPaid: "Zusätzlich gezahlt",
        .schedule: "Plan",
        .balance: "Saldo",
        .openingBalance: "Anfangssaldo",
        .interest: "Zins",
        .principal: "Tilgung",
        .paidToDate: "Bisher gezahlt",
        .endingBalance: "Endsaldo",
        .reset: "Zurücksetzen",
        .language: "Sprache",
        .disclaimer: "Nur eine informative Schätzung. Die Berechnung der Bank kann abweichen.",
        .chart: "Saldo-Diagramm",
        .delete: "Löschen",
        .scenario: "Szenario",
        .settings: "Einstellungen",
        .currency: "Währung",
        .export: "Export",
        .exportPDF: "PDF exportieren",
        .exportXLS: "XLS exportieren",
        .graphs: "Diagramme",
        .paymentSplit: "Zahlungsaufteilung",
        .remainingDebt: "Restschuld",
        .loanTracking: "Kreditverfolgung",
        .paymentStartDate: "Startdatum der Zahlung",
        .paymentDueDay: "Fälligkeitstag",
        .paymentReminder: "Zahlungserinnerung",
        .reminderScheduled: "Monatliche Erinnerung geplant",
        .reminderDisabled: "Zahlungserinnerung deaktiviert",
        .reminderDenied: "Mitteilungen sind nicht aktiviert",
        .paymentDueBody: "Ihre Kreditrate ist fällig.",
        .remainingAsOfToday: "Stand heute",
        .loanStructure: "Kreditstruktur",
        .pay: "Zahlen",
        .fulfilled: "Erfüllt",
        .appearance: "Darstellung",
        .systemAppearance: "System",
        .lightAppearance: "Hell",
        .darkAppearance: "Dunkel",
        .contact: "Kontakt",
        .appVersion: "App-Version",
        .termsOfService: "Nutzungsbedingungen",
        .privacyStatement: "Datenschutzerklärung",
        .legal: "Rechtliches",
        .done: "Fertig",
        .rateTitle: "Loanex bewerten",
        .rateMessage: "Wenn Loanex hilfreich ist, bewerten Sie die App bitte im App Store. Ihre Sterne helfen anderen, die App zu finden.",
        .rateNow: "Jetzt bewerten",
        .rateLater: "Später",
        .rateNever: "Nein danke"
    ]

    private let spanish: [CopyKey: String] = [
        .title: "Loanex",
        .subtitle: "Anualidad, amortización anticipada, TAE y coste total",
        .basics: "Préstamo",
        .loanAmount: "Importe del préstamo",
        .annualRate: "Interés anual",
        .termMonths: "Plazo en meses",
        .monthlyPayment: "Cuota mensual",
        .calculatePayment: "Calcular cuota",
        .initialCosts: "Costes iniciales",
        .monthlyCosts: "Costes mensuales",
        .prepayments: "Amortizaciones anticipadas",
        .addPrepayment: "Añadir amortización",
        .noPrepayments: "Sin amortizaciones",
        .month: "Mes",
        .amount: "Importe",
        .aid: "Ayuda",
        .prepaymentFee: "Comisión de amortización",
        .contractCost: "Coste de cambio de contrato",
        .newPayment: "Nueva cuota mensual",
        .reduce: "Reducir",
        .payment: "Cuota",
        .term: "Plazo",
        .interestChanges: "Cambios de interés",
        .addInterest: "Añadir cambio de interés",
        .noInterestChanges: "Sin cambios de interés",
        .newRate: "Nuevo interés anual",
        .summary: "Resumen",
        .baseContract: "Base",
        .withChanges: "Modificado",
        .difference: "Diferencia",
        .payoffMonths: "Meses de pago",
        .interestCosts: "Intereses y costes",
        .otherExpenses: "Otros gastos",
        .investedPrepayment: "Amortización invertida",
        .supportAid: "Ayudas",
        .totalPaid: "Total pagado",
        .saved: "Ahorrado",
        .realAPR: "TAE real",
        .maxMonthlyPayment: "Mayor cuota mensual",
        .extraPaid: "Extra pagado al préstamo",
        .schedule: "Calendario",
        .balance: "Saldo",
        .openingBalance: "Saldo inicial",
        .interest: "Interés",
        .principal: "Principal",
        .paidToDate: "Pagado hasta ahora",
        .endingBalance: "Saldo final",
        .reset: "Restablecer",
        .language: "Idioma",
        .disclaimer: "Estimación meramente informativa. El cálculo contractual del banco puede diferir.",
        .chart: "Gráfico de saldo",
        .delete: "Eliminar",
        .scenario: "Escenario",
        .settings: "Ajustes",
        .currency: "Moneda",
        .export: "Exportar",
        .exportPDF: "Exportar PDF",
        .exportXLS: "Exportar XLS",
        .graphs: "Gráficos",
        .paymentSplit: "Desglose del pago",
        .remainingDebt: "Deuda restante",
        .loanTracking: "Seguimiento del préstamo",
        .paymentStartDate: "Fecha de inicio del pago",
        .paymentDueDay: "Día de vencimiento",
        .paymentReminder: "Recordatorio de pago",
        .reminderScheduled: "Recordatorio mensual programado",
        .reminderDisabled: "Recordatorio de pago desactivado",
        .reminderDenied: "Las notificaciones no están activadas",
        .paymentDueBody: "Tu pago del préstamo vence hoy.",
        .remainingAsOfToday: "A fecha de hoy",
        .loanStructure: "Estructura del préstamo",
        .pay: "Pagar",
        .fulfilled: "Cumplido",
        .appearance: "Apariencia",
        .systemAppearance: "Sistema",
        .lightAppearance: "Claro",
        .darkAppearance: "Oscuro",
        .contact: "Contacto",
        .appVersion: "Versión de la app",
        .termsOfService: "Términos de servicio",
        .privacyStatement: "Declaración de privacidad",
        .legal: "Legal",
        .done: "Listo",
        .rateTitle: "Valora Loanex",
        .rateMessage: "Si Loanex te resulta útil, valóralo en App Store. Tus estrellas ayudan a que otras personas encuentren la app.",
        .rateNow: "Valorar ahora",
        .rateLater: "Más tarde",
        .rateNever: "No, gracias"
    ]

    private let italian: [CopyKey: String] = [
        .title: "Loanex",
        .subtitle: "Rata, estinzione anticipata, TAEG e costo totale",
        .basics: "Prestito",
        .loanAmount: "Importo del prestito",
        .annualRate: "Interesse annuo",
        .termMonths: "Durata in mesi",
        .monthlyPayment: "Rata mensile",
        .calculatePayment: "Calcola rata",
        .initialCosts: "Costi iniziali",
        .monthlyCosts: "Costi mensili",
        .prepayments: "Estinzioni anticipate",
        .addPrepayment: "Aggiungi estinzione",
        .noPrepayments: "Nessuna estinzione",
        .month: "Mese",
        .amount: "Importo",
        .aid: "Aiuto",
        .prepaymentFee: "Commissione estinzione",
        .contractCost: "Costo modifica contratto",
        .newPayment: "Nuova rata mensile",
        .reduce: "Riduci",
        .payment: "Rata",
        .term: "Durata",
        .interestChanges: "Variazioni interesse",
        .addInterest: "Aggiungi variazione",
        .noInterestChanges: "Nessuna variazione",
        .newRate: "Nuovo interesse annuo",
        .summary: "Riepilogo",
        .baseContract: "Base",
        .withChanges: "Modificato",
        .difference: "Differenza",
        .payoffMonths: "Mesi di rimborso",
        .interestCosts: "Interessi e costi",
        .otherExpenses: "Altre spese",
        .investedPrepayment: "Estinzione investita",
        .supportAid: "Aiuti",
        .totalPaid: "Totale pagato",
        .saved: "Risparmiato",
        .realAPR: "TAEG reale",
        .maxMonthlyPayment: "Rata mensile massima",
        .extraPaid: "Extra pagato sul prestito",
        .schedule: "Piano",
        .balance: "Saldo",
        .openingBalance: "Saldo iniziale",
        .interest: "Interesse",
        .principal: "Capitale",
        .paidToDate: "Pagato finora",
        .endingBalance: "Saldo finale",
        .reset: "Azzera",
        .language: "Lingua",
        .disclaimer: "Stima solo informativa. Il calcolo contrattuale della banca può differire.",
        .chart: "Grafico saldo",
        .delete: "Elimina",
        .scenario: "Scenario",
        .settings: "Impostazioni",
        .currency: "Valuta",
        .export: "Esporta",
        .exportPDF: "Esporta PDF",
        .exportXLS: "Esporta XLS",
        .graphs: "Grafici",
        .paymentSplit: "Ripartizione pagamento",
        .remainingDebt: "Debito residuo",
        .loanTracking: "Monitoraggio prestito",
        .paymentStartDate: "Data inizio pagamenti",
        .paymentDueDay: "Giorno di scadenza",
        .paymentReminder: "Promemoria pagamento",
        .reminderScheduled: "Promemoria mensile programmato",
        .reminderDisabled: "Promemoria pagamento disattivato",
        .reminderDenied: "Le notifiche non sono abilitate",
        .paymentDueBody: "La rata del prestito è in scadenza.",
        .remainingAsOfToday: "A oggi",
        .loanStructure: "Struttura del prestito",
        .pay: "Paga",
        .fulfilled: "Completato",
        .appearance: "Aspetto",
        .systemAppearance: "Sistema",
        .lightAppearance: "Chiaro",
        .darkAppearance: "Scuro",
        .contact: "Contatto",
        .appVersion: "Versione app",
        .termsOfService: "Termini di servizio",
        .privacyStatement: "Informativa privacy",
        .legal: "Legale",
        .done: "Fine",
        .rateTitle: "Valuta Loanex",
        .rateMessage: "Se Loanex ti è utile, valuta l'app su App Store. Le tue stelle aiutano altre persone a trovarla.",
        .rateNow: "Valuta ora",
        .rateLater: "Più tardi",
        .rateNever: "No grazie"
    ]

    private let french: [CopyKey: String] = [
        .title: "Loanex",
        .subtitle: "Annuité, remboursement anticipé, TAEG et coût total",
        .basics: "Prêt",
        .loanAmount: "Montant du prêt",
        .annualRate: "Intérêt annuel",
        .termMonths: "Durée en mois",
        .monthlyPayment: "Mensualité",
        .calculatePayment: "Calculer la mensualité",
        .initialCosts: "Frais initiaux",
        .monthlyCosts: "Frais mensuels",
        .prepayments: "Remboursements anticipés",
        .addPrepayment: "Ajouter un remboursement",
        .noPrepayments: "Aucun remboursement anticipé",
        .month: "Mois",
        .amount: "Montant",
        .aid: "Aide",
        .prepaymentFee: "Frais de remboursement",
        .contractCost: "Frais de modification",
        .newPayment: "Nouvelle mensualité",
        .reduce: "Réduire",
        .payment: "Mensualité",
        .term: "Durée",
        .interestChanges: "Changements de taux",
        .addInterest: "Ajouter un changement",
        .noInterestChanges: "Aucun changement de taux",
        .newRate: "Nouveau taux annuel",
        .summary: "Résumé",
        .baseContract: "Base",
        .withChanges: "Modifié",
        .difference: "Différence",
        .payoffMonths: "Mois de remboursement",
        .interestCosts: "Intérêts et frais",
        .otherExpenses: "Autres dépenses",
        .investedPrepayment: "Remboursement investi",
        .supportAid: "Aides",
        .totalPaid: "Total payé",
        .saved: "Économisé",
        .realAPR: "TAEG réel",
        .maxMonthlyPayment: "Mensualité maximale",
        .extraPaid: "Supplément payé",
        .schedule: "Échéancier",
        .balance: "Solde",
        .openingBalance: "Solde initial",
        .interest: "Intérêt",
        .principal: "Capital",
        .paidToDate: "Payé à ce jour",
        .endingBalance: "Solde final",
        .reset: "Réinitialiser",
        .language: "Langue",
        .disclaimer: "Estimation informative uniquement. Le calcul contractuel de la banque peut différer.",
        .chart: "Graphique du solde",
        .delete: "Supprimer",
        .scenario: "Scénario",
        .settings: "Réglages",
        .currency: "Devise",
        .export: "Exporter",
        .exportPDF: "Exporter PDF",
        .exportXLS: "Exporter XLS",
        .graphs: "Graphiques",
        .paymentSplit: "Répartition du paiement",
        .remainingDebt: "Dette restante",
        .loanTracking: "Suivi du prêt",
        .paymentStartDate: "Date de début des paiements",
        .paymentDueDay: "Jour d'échéance",
        .paymentReminder: "Rappel de paiement",
        .reminderScheduled: "Rappel mensuel programmé",
        .reminderDisabled: "Rappel de paiement désactivé",
        .reminderDenied: "Les notifications ne sont pas activées",
        .paymentDueBody: "Votre paiement de prêt est dû.",
        .remainingAsOfToday: "À ce jour",
        .loanStructure: "Structure du prêt",
        .pay: "Payer",
        .fulfilled: "Effectué",
        .appearance: "Apparence",
        .systemAppearance: "Système",
        .lightAppearance: "Clair",
        .darkAppearance: "Sombre",
        .contact: "Contact",
        .appVersion: "Version de l'app",
        .termsOfService: "Conditions d'utilisation",
        .privacyStatement: "Déclaration de confidentialité",
        .legal: "Mentions légales",
        .done: "OK",
        .rateTitle: "Noter Loanex",
        .rateMessage: "Si Loanex vous est utile, veuillez le noter dans l'App Store. Vos étoiles aident d'autres personnes à trouver l'app.",
        .rateNow: "Noter maintenant",
        .rateLater: "Plus tard",
        .rateNever: "Non merci"
    ]
}
