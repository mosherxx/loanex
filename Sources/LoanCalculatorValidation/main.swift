import Foundation
import LoanCalculatorCore

@discardableResult
func expect(_ condition: @autoclosure () -> Bool, _ message: String) -> Bool {
    if condition() {
        return true
    }
    FileHandle.standardError.write(Data("Validation failed: \(message)\n".utf8))
    exit(1)
}

let monthlyRate = 3.5 / 1200
expect(
    LoanCalculator.monthlyPayment(principal: 10_000_000, monthlyRate: monthlyRate, months: 180) == 71_489,
    "default monthly payment should match the source website formula"
)

let defaultResult = LoanCalculator.calculate(LoanInput())
expect(defaultResult.base.months == 180, "base payoff months")
expect(defaultResult.modified.months == 180, "modified payoff months")
expect(defaultResult.base.interestAndCosts == 2_867_851, "base interest total")
expect(defaultResult.modified.totalPaid == 12_867_851, "modified total paid")
expect(defaultResult.modified.maximumMonthlyPayment == 71_489, "largest monthly payment")
expect(defaultResult.schedule.count == 181, "schedule row count")
expect(defaultResult.schedule.last?.endingBalance == 0, "final balance")

let prepaymentResult = LoanCalculator.calculate(
    LoanInput(
        prepayments: [
            Prepayment(month: 24, amount: 1_000_000, aid: 100_000, feeRatePercent: 1, mode: .payment)
        ]
    )
)
expect(prepaymentResult.modified.months == 180, "payment-reduction prepayment keeps term")
expect(prepaymentResult.modified.aid == 100_000, "aid is counted")
expect(prepaymentResult.modified.prepaymentInvestment == 900_000, "prepayment investment excludes aid")
expect(prepaymentResult.modified.interestAndCosts < prepaymentResult.base.interestAndCosts, "prepayment lowers interest")
expect(prepaymentResult.difference.saved > 0, "prepayment saves money")

let interestChangeResult = LoanCalculator.calculate(
    LoanInput(
        interestChanges: [
            InterestChange(month: 36, annualRatePercent: 2.5, mode: .term)
        ]
    )
)
expect(interestChangeResult.modified.months < interestChangeResult.base.months, "term-mode lower rate shortens term")
expect(interestChangeResult.modified.interestAndCosts < interestChangeResult.base.interestAndCosts, "lower rate reduces interest")

print("LoanCalculatorValidation passed")
