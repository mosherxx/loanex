import XCTest
@testable import LoanCalculatorCore

final class LoanCalculatorCoreTests: XCTestCase {
    func testDefaultPaymentMatchesWebsiteFormula() {
        let monthlyRate = 3.5 / 1200
        XCTAssertEqual(
            LoanCalculator.monthlyPayment(principal: 10_000_000, monthlyRate: monthlyRate, months: 180),
            71_489
        )
    }

    func testDefaultCalculationMatchesWebsiteBaseline() {
        let result = LoanCalculator.calculate(LoanInput())

        XCTAssertEqual(result.base.months, 180)
        XCTAssertEqual(result.modified.months, 180)
        XCTAssertEqual(result.base.interestAndCosts, 2_867_851)
        XCTAssertEqual(result.modified.totalPaid, 12_867_851)
        XCTAssertEqual(result.modified.maximumMonthlyPayment, 71_489)
        XCTAssertEqual(result.schedule.count, 181)
        XCTAssertEqual(result.schedule.last?.endingBalance, 0)
    }

    func testPrepaymentCanReduceInstallmentLikeTheWebsite() {
        let input = LoanInput(
            prepayments: [
                Prepayment(month: 24, amount: 1_000_000, aid: 100_000, feeRatePercent: 1, mode: .payment)
            ]
        )

        let result = LoanCalculator.calculate(input)

        XCTAssertEqual(result.modified.months, 180)
        XCTAssertEqual(result.modified.aid, 100_000)
        XCTAssertEqual(result.modified.prepaymentInvestment, 900_000)
        XCTAssertLessThan(result.modified.interestAndCosts, result.base.interestAndCosts)
        XCTAssertGreaterThan(result.difference.saved, 0)
    }

    func testInterestChangeCanKeepPaymentAndShortenTerm() {
        let input = LoanInput(
            interestChanges: [
                InterestChange(month: 36, annualRatePercent: 2.5, mode: .term)
            ]
        )

        let result = LoanCalculator.calculate(input)

        XCTAssertLessThan(result.modified.months, result.base.months)
        XCTAssertLessThan(result.modified.interestAndCosts, result.base.interestAndCosts)
    }

    func testSavedInputFromOlderVersionsDecodesWithTrackingDefaults() throws {
        let json = """
        {
          "principal": 5000000,
          "annualRatePercent": 4.2,
          "durationMonths": 120,
          "monthlyPayment": 51000,
          "initialCosts": 10000,
          "monthlyCosts": 500,
          "prepayments": [],
          "interestChanges": []
        }
        """

        let input = try JSONDecoder().decode(LoanInput.self, from: Data(json.utf8))

        XCTAssertEqual(input.principal, 5_000_000)
        XCTAssertNil(input.startDate)
        XCTAssertEqual(input.paymentDueDay, 1)
        XCTAssertFalse(input.reminderEnabled)
    }
}
