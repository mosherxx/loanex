import Foundation

public enum ReductionMode: String, Codable, CaseIterable, Sendable {
    case payment
    case term
}

public struct Prepayment: Identifiable, Codable, Equatable, Sendable {
    public var id: UUID
    public var month: Int
    public var amount: Double
    public var aid: Double
    public var feeRatePercent: Double
    public var contractChangeCost: Double
    public var newMonthlyPayment: Double
    public var mode: ReductionMode

    public init(
        id: UUID = UUID(),
        month: Int = 0,
        amount: Double = 0,
        aid: Double = 0,
        feeRatePercent: Double = 0,
        contractChangeCost: Double = 0,
        newMonthlyPayment: Double = 0,
        mode: ReductionMode = .payment
    ) {
        self.id = id
        self.month = month
        self.amount = amount
        self.aid = aid
        self.feeRatePercent = feeRatePercent
        self.contractChangeCost = contractChangeCost
        self.newMonthlyPayment = newMonthlyPayment
        self.mode = mode
    }
}

public struct InterestChange: Identifiable, Codable, Equatable, Sendable {
    public var id: UUID
    public var month: Int
    public var annualRatePercent: Double
    public var mode: ReductionMode

    public init(
        id: UUID = UUID(),
        month: Int = 0,
        annualRatePercent: Double = 0,
        mode: ReductionMode = .payment
    ) {
        self.id = id
        self.month = month
        self.annualRatePercent = annualRatePercent
        self.mode = mode
    }
}

public struct LoanInput: Codable, Equatable, Sendable {
    public var principal: Double
    public var annualRatePercent: Double
    public var durationMonths: Int
    public var monthlyPayment: Double
    public var initialCosts: Double
    public var monthlyCosts: Double
    public var startDate: Date?
    public var paymentDueDay: Int
    public var reminderEnabled: Bool
    public var prepayments: [Prepayment]
    public var interestChanges: [InterestChange]

    public init(
        principal: Double = 10_000_000,
        annualRatePercent: Double = 3.5,
        durationMonths: Int = 180,
        monthlyPayment: Double = 71_489,
        initialCosts: Double = 0,
        monthlyCosts: Double = 0,
        startDate: Date? = nil,
        paymentDueDay: Int = 1,
        reminderEnabled: Bool = false,
        prepayments: [Prepayment] = [],
        interestChanges: [InterestChange] = []
    ) {
        self.principal = principal
        self.annualRatePercent = annualRatePercent
        self.durationMonths = durationMonths
        self.monthlyPayment = monthlyPayment
        self.initialCosts = initialCosts
        self.monthlyCosts = monthlyCosts
        self.startDate = startDate
        self.paymentDueDay = paymentDueDay
        self.reminderEnabled = reminderEnabled
        self.prepayments = prepayments
        self.interestChanges = interestChanges
    }

    private enum CodingKeys: String, CodingKey {
        case principal
        case annualRatePercent
        case durationMonths
        case monthlyPayment
        case initialCosts
        case monthlyCosts
        case startDate
        case paymentDueDay
        case reminderEnabled
        case prepayments
        case interestChanges
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        principal = try container.decodeIfPresent(Double.self, forKey: .principal) ?? 10_000_000
        annualRatePercent = try container.decodeIfPresent(Double.self, forKey: .annualRatePercent) ?? 3.5
        durationMonths = try container.decodeIfPresent(Int.self, forKey: .durationMonths) ?? 180
        monthlyPayment = try container.decodeIfPresent(Double.self, forKey: .monthlyPayment) ?? 71_489
        initialCosts = try container.decodeIfPresent(Double.self, forKey: .initialCosts) ?? 0
        monthlyCosts = try container.decodeIfPresent(Double.self, forKey: .monthlyCosts) ?? 0
        startDate = try container.decodeIfPresent(Date.self, forKey: .startDate)
        paymentDueDay = try container.decodeIfPresent(Int.self, forKey: .paymentDueDay) ?? 1
        reminderEnabled = try container.decodeIfPresent(Bool.self, forKey: .reminderEnabled) ?? false
        prepayments = try container.decodeIfPresent([Prepayment].self, forKey: .prepayments) ?? []
        interestChanges = try container.decodeIfPresent([InterestChange].self, forKey: .interestChanges) ?? []
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(principal, forKey: .principal)
        try container.encode(annualRatePercent, forKey: .annualRatePercent)
        try container.encode(durationMonths, forKey: .durationMonths)
        try container.encode(monthlyPayment, forKey: .monthlyPayment)
        try container.encode(initialCosts, forKey: .initialCosts)
        try container.encode(monthlyCosts, forKey: .monthlyCosts)
        try container.encodeIfPresent(startDate, forKey: .startDate)
        try container.encode(paymentDueDay, forKey: .paymentDueDay)
        try container.encode(reminderEnabled, forKey: .reminderEnabled)
        try container.encode(prepayments, forKey: .prepayments)
        try container.encode(interestChanges, forKey: .interestChanges)
    }
}

public struct Summary: Equatable, Sendable {
    public var months: Int
    public var interestAndCosts: Double
    public var otherExpenses: Double
    public var prepaymentInvestment: Double
    public var aid: Double
    public var totalPaid: Double
    public var realAPRPercent: Double
    public var maximumMonthlyPayment: Double
    public var extraPaidOnLoan: Double

    public init(
        months: Int = 0,
        interestAndCosts: Double = 0,
        otherExpenses: Double = 0,
        prepaymentInvestment: Double = 0,
        aid: Double = 0,
        totalPaid: Double = 0,
        realAPRPercent: Double = 0,
        maximumMonthlyPayment: Double = 0,
        extraPaidOnLoan: Double = 0
    ) {
        self.months = months
        self.interestAndCosts = interestAndCosts
        self.otherExpenses = otherExpenses
        self.prepaymentInvestment = prepaymentInvestment
        self.aid = aid
        self.totalPaid = totalPaid
        self.realAPRPercent = realAPRPercent
        self.maximumMonthlyPayment = maximumMonthlyPayment
        self.extraPaidOnLoan = extraPaidOnLoan
    }
}

public struct Difference: Equatable, Sendable {
    public var months: Int
    public var interestAndCosts: Double
    public var otherExpenses: Double
    public var prepaymentInvestment: Double
    public var aid: Double
    public var totalPaid: Double
    public var realAPRPercent: Double
    public var maximumMonthlyPayment: Double
    public var extraPaidOnLoan: Double
    public var saved: Double
}

public struct ScheduleRow: Identifiable, Equatable, Sendable {
    public enum Kind: Equatable, Sendable {
        case opening
        case payment
        case interestChange
        case prepayment
    }

    public var id: Int
    public var month: Int
    public var kind: Kind
    public var openingBalance: Double?
    public var payment: Double?
    public var annualRatePercent: Double?
    public var interest: Double?
    public var principal: Double?
    public var paidToDate: Double?
    public var endingBalance: Double?
}

public struct CalculationResult: Sendable {
    public var base: Summary
    public var modified: Summary
    public var difference: Difference
    public var schedule: [ScheduleRow]
    public var balanceByMonth: [(month: Int, balance: Double)]
    public var balanceByYear: [(year: Int, balance: Double)]
}

public enum LoanCalculator {
    public static func monthlyPayment(principal: Double, monthlyRate: Double, months: Int) -> Double {
        guard principal > 0, months > 0 else { return 0 }
        guard monthlyRate != 0 else { return round(principal / Double(months) + 0.5) }
        let power = pow(1 + monthlyRate, Double(months))
        return round(principal * power * monthlyRate / (power - 1) + 0.5)
    }

    public static func durationMonths(balance: Double, monthlyRate: Double, payment: Double) -> Int {
        guard balance > 0, payment > 0 else { return 0 }
        var remaining = balance
        var months = 0
        while remaining > 0, months < 10_000 {
            let interest = round(remaining * monthlyRate)
            let principal = payment - interest
            if principal <= 0 { return 10_000 }
            remaining -= principal
            months += 1
        }
        return months
    }

    public static func realAPRPercent(startPrice: Double, fullPrice: Double, duration: Int) -> Double {
        guard startPrice > 0, fullPrice > 0, duration > 0 else { return 0 }
        let monthly = fullPrice / Double(duration)
        var rate = 0.000001
        var calculatedPrice = startPrice + 1
        while startPrice < calculatedPrice, rate < 10 {
            rate += 0.000001
            calculatedPrice = monthly * ((1 / rate) - (1 / (rate * pow(1 + rate, Double(duration)))))
        }
        return (rate * 12 * 100 * 1000).rounded() / 1000
    }

    public static func calculate(_ input: LoanInput) -> CalculationResult {
        let base = calculateBase(input)
        let modified = calculateModified(input)
        let difference = Difference(
            months: base.months - modified.summary.months,
            interestAndCosts: base.interestAndCosts - modified.summary.interestAndCosts,
            otherExpenses: modified.summary.otherExpenses - base.otherExpenses,
            prepaymentInvestment: modified.summary.prepaymentInvestment,
            aid: modified.summary.aid,
            totalPaid: base.totalPaid - modified.summary.totalPaid,
            realAPRPercent: ((base.realAPRPercent - modified.summary.realAPRPercent) * 1000).rounded() / 1000,
            maximumMonthlyPayment: input.monthlyPayment - modified.maximumPaymentWithoutMonthlyCosts,
            extraPaidOnLoan: modified.summary.extraPaidOnLoan - base.extraPaidOnLoan,
            saved: base.interestAndCosts - modified.summary.interestAndCosts - (modified.summary.otherExpenses - base.otherExpenses) + modified.summary.aid
        )
        return CalculationResult(
            base: base,
            modified: modified.summary,
            difference: difference,
            schedule: modified.schedule,
            balanceByMonth: modified.balanceByMonth,
            balanceByYear: modified.balanceByYear
        )
    }

    private static func calculateBase(_ input: LoanInput) -> Summary {
        let monthlyRate = input.annualRatePercent / 1200
        var remaining = input.principal
        var interestTotal = 0.0
        var otherExpenses = input.initialCosts
        var month = 1

        while month <= input.durationMonths, remaining >= 0 {
            let interest = round(remaining * monthlyRate)
            let principal = input.monthlyPayment - interest
            remaining -= principal
            interestTotal += interest
            otherExpenses += input.monthlyCosts
            month += 1
        }

        let months = month - 1
        let totalPaid = interestTotal + input.principal + otherExpenses
        let apr = realAPRPercent(startPrice: input.principal, fullPrice: totalPaid, duration: months)
        return Summary(
            months: months,
            interestAndCosts: interestTotal,
            otherExpenses: otherExpenses,
            totalPaid: totalPaid,
            realAPRPercent: apr,
            maximumMonthlyPayment: input.monthlyPayment + input.monthlyCosts,
            extraPaidOnLoan: interestTotal + otherExpenses
        )
    }

    private struct ModifiedResult {
        var summary: Summary
        var maximumPaymentWithoutMonthlyCosts: Double
        var schedule: [ScheduleRow]
        var balanceByMonth: [(month: Int, balance: Double)]
        var balanceByYear: [(year: Int, balance: Double)]
    }

    private static func calculateModified(_ input: LoanInput) -> ModifiedResult {
        var remaining = input.principal
        let startLoan = input.principal
        var monthlyRate = input.annualRatePercent / 1200
        var payment = input.monthlyPayment
        var remainingTerm = input.durationMonths
        var paidPrincipal = 0.0
        var interestTotal = 0.0
        var totalAid = 0.0
        var prepaymentInvestment = 0.0
        var otherExpensesTotal = input.initialCosts
        var maxMonthlyPayment = 0.0
        var rowID = 0
        var schedule: [ScheduleRow] = []
        var balanceByMonth: [(month: Int, balance: Double)] = [(0, remaining)]
        var balanceByYear: [(year: Int, balance: Double)] = [(0, remaining)]

        func append(_ row: ScheduleRow) {
            schedule.append(row)
            rowID += 1
        }

        append(ScheduleRow(
            id: rowID,
            month: 0,
            kind: .opening,
            openingBalance: nil,
            payment: nil,
            annualRatePercent: (monthlyRate * 1200 * 100).rounded() / 100,
            interest: nil,
            principal: nil,
            paidToDate: nil,
            endingBalance: remaining
        ))

        let prepayments = input.prepayments
            .filter { $0.month > 0 && $0.amount > 0 }
            .sorted { $0.month < $1.month }
        let interestChanges = input.interestChanges
            .filter { $0.month > 0 && $0.annualRatePercent > 0 }
            .sorted { $0.month < $1.month }

        var month = 1
        while remaining > 0, month <= 1000 {
            for change in interestChanges where change.month == month {
                monthlyRate = change.annualRatePercent / 1200
                if change.mode == .payment {
                    payment = monthlyPayment(principal: remaining, monthlyRate: monthlyRate, months: remainingTerm)
                } else {
                    remainingTerm = durationMonths(balance: remaining, monthlyRate: monthlyRate, payment: payment)
                }
                append(ScheduleRow(
                    id: rowID,
                    month: month,
                    kind: .interestChange,
                    openingBalance: nil,
                    payment: nil,
                    annualRatePercent: (monthlyRate * 1200 * 100).rounded() / 100,
                    interest: nil,
                    principal: nil,
                    paidToDate: nil,
                    endingBalance: nil
                ))
            }

            for prepayment in prepayments where prepayment.month == month {
                var creditedAmount = prepayment.amount
                if prepayment.mode != .payment {
                    creditedAmount -= prepayment.contractChangeCost
                }
                creditedAmount -= creditedAmount * (prepayment.feeRatePercent / 100)

                let localLoss = prepayment.mode == .payment
                    ? prepayment.amount - creditedAmount
                    : prepayment.contractChangeCost + prepayment.amount - creditedAmount

                guard creditedAmount > 0 else { continue }
                prepaymentInvestment += prepayment.amount - prepayment.aid
                totalAid += prepayment.aid
                otherExpensesTotal += localLoss
                remaining = max(0, remaining - creditedAmount)
                paidPrincipal += creditedAmount

                if prepayment.mode == .payment {
                    payment = monthlyPayment(principal: remaining, monthlyRate: monthlyRate, months: remainingTerm)
                } else {
                    if prepayment.newMonthlyPayment != 0 {
                        payment = abs(prepayment.newMonthlyPayment)
                    }
                    remainingTerm = durationMonths(balance: remaining, monthlyRate: monthlyRate, payment: payment)
                }

                append(ScheduleRow(
                    id: rowID,
                    month: month,
                    kind: .prepayment,
                    openingBalance: nil,
                    payment: nil,
                    annualRatePercent: nil,
                    interest: nil,
                    principal: creditedAmount,
                    paidToDate: nil,
                    endingBalance: nil
                ))
            }

            let openingBalance = remaining
            let interest = round(remaining * monthlyRate)
            var principal = payment - interest
            remaining -= principal
            interestTotal += interest
            otherExpensesTotal += input.monthlyCosts

            if remaining < 0 {
                remaining = 0
                principal = openingBalance
                payment = principal + interest
            }

            paidPrincipal += principal
            maxMonthlyPayment = max(maxMonthlyPayment, payment)

            append(ScheduleRow(
                id: rowID,
                month: month,
                kind: .payment,
                openingBalance: openingBalance,
                payment: payment,
                annualRatePercent: (monthlyRate * 1200 * 100).rounded() / 100,
                interest: interest,
                principal: principal,
                paidToDate: paidPrincipal + interestTotal,
                endingBalance: remaining
            ))

            balanceByMonth.append((month, remaining))
            if month % 12 == 0 {
                balanceByYear.append((month / 12, remaining))
            }
            remainingTerm -= 1
            month += 1
        }

        let months = month - 1
        let totalPaid = interestTotal + startLoan + otherExpensesTotal
        let apr = realAPRPercent(startPrice: startLoan, fullPrice: totalPaid, duration: months)
        let summary = Summary(
            months: months,
            interestAndCosts: interestTotal,
            otherExpenses: otherExpensesTotal,
            prepaymentInvestment: prepaymentInvestment,
            aid: totalAid,
            totalPaid: totalPaid,
            realAPRPercent: apr,
            maximumMonthlyPayment: maxMonthlyPayment + input.monthlyCosts,
            extraPaidOnLoan: interestTotal + otherExpensesTotal - totalAid
        )
        return ModifiedResult(
            summary: summary,
            maximumPaymentWithoutMonthlyCosts: maxMonthlyPayment,
            schedule: schedule,
            balanceByMonth: balanceByMonth,
            balanceByYear: balanceByYear
        )
    }
}
