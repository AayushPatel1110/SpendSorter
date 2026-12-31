package com.spendsorter

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

// Sample wording is made up. Replace it with real, masked HDFC alerts.
class ParserTest {
    @Test fun debitWithNameAndReference() {
        val a = Parser.parse("Rs.80.00 has been debited from account **1234 to VPA sharma@okaxis SHARMA TEA STALL on 30-12-26. Your UPI transaction reference number is 123456789012.")!!
        assertEquals(8000L, a.paise)
        assertEquals(true, a.debit)
        assertEquals("SHARMA TEA STALL", a.payee)
        assertEquals("sharma@okaxis", a.payeeKey)
        assertEquals("123456789012", a.reference)
        assertEquals("Cafe", Parser.guess(a.payee))
    }

    // Real HDFC wording, with a made-up name and numbers.
    @Test fun hdfcUpiEmail() {
        val mail = """Dear Customer,

            Greetings from HDFC Bank!

            Rs.1.00 is debited from your account ending 0000 towards VPA ***********ab12@okaxis (TEST PERSON NAME) on 30-12-26.

            UPI transaction reference no.: 100000000001.

            If you did not authorize this transaction, please report it immediately.
            a. When in India (Toll free): 1800 000 0000
            b. When abroad: 9100 00000000
            c. Or SMS 'BLOCK UPI' to 7300000000."""
        val a = Parser.parse(mail)!!
        assertEquals(100L, a.paise)
        assertEquals(true, a.debit)
        assertEquals("TEST PERSON NAME", a.payee)
        assertEquals("***********ab12@okaxis|test person name", a.payeeKey)
        assertEquals("100000000001", a.reference)
    }

    @Test fun referenceFromGmailPreview() {
        val preview = "You have done a UPI txn. Check details!\nUPI transaction reference no.: 100000000001.For more details"
        assertNull(Parser.parse(preview))
        assertEquals("100000000001", Parser.referenceIn(preview))
    }

    // HDFC SMS wording, with made-up names and numbers.
    @Test fun smsSent() {
        val a = Parser.parse("Sent Rs.9.00\nFrom HDFC Bank A/C *0000\nTo TEST STORE\nOn 30/12/26\nRef 100000000001\nNot You?\nCall 18000000000/SMS BLOCK UPI to 7000000000")!!
        assertEquals(900L, a.paise)
        assertEquals(true, a.debit)
        assertEquals("TEST STORE", a.payee)
        assertEquals("100000000001", a.reference)
    }

    @Test fun smsCreditAlert() {
        val a = Parser.parse("Credit Alert!\nRs.5.00 credited to HDFC Bank A/c XX0000 on 30-12-26 from VPA test@ybl (UPI 100000000002)")!!
        assertEquals(false, a.debit)
        assertEquals("test@ybl", a.payee)
        assertEquals("100000000002", a.reference)
    }

    @Test fun smsReceived() {
        val a = Parser.parse("Received!\nINR 1,000.50 in HDFC Bank A/c xx0000\nOn 30-12-26\nFor IMPS -Test Sender Limited- 100000000003\nAvl bal INR 5,000.00")!!
        assertEquals(100050L, a.paise)
        assertEquals(false, a.debit)
        assertEquals("Test Sender Limited", a.payee)
        assertEquals("100000000003", a.reference)
    }

    @Test fun onlyBankSenders() {
        assertEquals("HDFC", Bank.name("AD-HDFCBK-S"))
        assertEquals("ICICI", Bank.name("VM-ICICIT-S"))
        assertNull(Bank.name("+919999999999"))
        assertNull(Bank.name("AX-CASH2U-P"))
    }

    @Test fun cooperativeBanks() {
        val a = Parser.parse("Your A/c SB/XX0000BNB BR is Credited with Amount INR500 by TRF FRM  BR. On 30-Dec-2026,Avbl Bal is INR 900.0 CR.")!!
        assertEquals(50000L, a.paise)
        assertEquals(false, a.debit)
        assertEquals("0000", a.account)
        val b = Parser.parse("Rs 2.50 is Credited to A/c SB:0000 on 30-12-2026 (Closing Bal.Rs 100.00)")!!
        assertEquals(250L, b.paise)
    }

    // Formats of other large banks, written from memory. Check them against real messages.
    @Test fun otherBanks() {
        val icici = Parser.parse("ICICI Bank Acct XX000 debited for Rs 100.00 on 30-Dec-26; TEST STORE credited. UPI:100000000004.")!!
        assertEquals("TEST STORE", icici.payee)
        assertEquals("100000000004", icici.reference)
        val sbi = Parser.parse("Dear UPI user A/C X0000 debited by 75.0 on date 30Dec26 trf to TEST STORE Refno 100000000005.")!!
        assertEquals(7500L, sbi.paise)
        assertEquals("TEST STORE", sbi.payee)
        val kotak = Parser.parse("Sent Rs.10.00 from Kotak Bank AC X0000 to test@ybl on 30-12-26.UPI Ref 100000000006.")!!
        assertEquals("test@ybl", kotak.payee)
        val axis = Parser.parse("INR 40.00 debited\nA/c no. XX0000\n30-12-26\nUPI/P2M/100000000007/TEST STORE\nNot you?")!!
        assertEquals("TEST STORE", axis.payee)
        assertEquals("0000", axis.account)
    }

    @Test fun ignoresMoneyAdsAndRequests() {
        listOf(
            "Rs.99,999 could be credited after successful completion. Apply now",
            "Rs99 is successfully credited. Your total wallet balance is Rs.999.",
            "Signature has requested money from you. On approving, Rs.999 will be debited from your account.",
            "Rs.500 of your Payout Request will be credited to Bank A/C no.xxxx0000",
            "Your account is credited with a 5 days unlimited pack.",
        ).forEach { assertNull(it, Parser.parse(it)) }
    }

    @Test fun paymentAppNotifications() {
        val got = PayApp.parse("TEST PERSON paid you ₹5.00", "food")!!
        assertEquals(false, got.debit)
        assertEquals(500L, got.paise)
        assertEquals("TEST PERSON", got.payee)
        val paid = PayApp.parse("Paytm", "Paid Rs.40 to TEST STORE from HDFC Bank")!!
        assertEquals(true, paid.debit)
        assertEquals("TEST STORE", paid.payee)
        listOf("You earned a reward!", "TEST requested ₹500", "Get ₹100 cashback, paid you back", "9 new notifications")
            .forEach { assertNull(it, PayApp.parse(it, "Tap to view.")) }
    }

    @Test fun credit() {
        val a = Parser.parse("Rs. 1,500.50 is successfully credited to your account **1234 by VPA ravi@ybl RAVI KUMAR on 30-12-26.")!!
        assertEquals(150050L, a.paise)
        assertEquals(false, a.debit)
        assertEquals("RAVI KUMAR", a.payee)
    }

    @Test fun cardSpend() {
        val a = Parser.parse("Rs 250 spent on your card ending 1234 at INDIAN OIL on 30-12-26")!!
        assertEquals("INDIAN OIL", a.payee)
        assertEquals("Petrol", Parser.guess(a.payee))
    }

    @Test fun cutOffPreviewKeepsAmountButNotHalfAPayee() {
        val a = Parser.parse("Rs.80.00 has been debited from account **1234 to VPA sharma@ok")!!
        assertEquals(8000L, a.paise)
        assertNull(a.payeeKey)
    }

    @Test fun ignoresOtherMail() {
        assertNull(Parser.parse("Your OTP for a payment of Rs.500 is 123456"))
        assertNull(Parser.parse("Rs.499 will be debited on 02-01-27 for your autopay"))
        assertNull(Parser.parse("Your payment of Rs.80 failed and was not debited."))
    }

    @Test fun oneEntryForSmsAndEmail() {
        val withRef = Alert(2000, true, "Demo", "demo", "123456789012", "HDFC ··1234")
        val noRef = withRef.copy(reference = null)
        val unkeyed = "2000|true|demo|1|HDFC ··1234"
        assertEquals(true, samePayment(unkeyed, "HDFC ··1234", withRef))
        assertEquals(true, samePayment("123456789012", "HDFC", noRef))
        // Two payments of the same amount keep their own entries.
        assertEquals(false, samePayment("999999999999", "HDFC ··1234", withRef))
        assertEquals(false, samePayment(unkeyed, "HDFC ··9999", withRef))
    }

    // Nagrik Bank wording, with made-up numbers.
    @Test fun nagrikCreditAndDebit() {
        fun sms(way: String) = "Your A/c.:SB/X00000 is $way by Rs. 1.00 by Trf. FRM UPI ON 31-DEC-2026RRN/100000000002/ " +
            "Avbl Bal is INR 500.00 If Not u? call - 00000000000 for other services clik here " +
            "https://example.test/block-unblock-debit-services-via-sms/ TEST NAGRIK SAHKARI BANK LTD"
        val credit = Parser.parse(sms("Cr"))!!
        val debit = Parser.parse(sms("Db"))!!
        assertEquals(false, credit.debit)
        assertEquals(true, debit.debit)
        assertEquals(100L, debit.paise)
        assertEquals("100000000002", debit.reference)
        assertEquals("00000", debit.account)
        assertEquals("UPI transfer", debit.payee)
        assertNull(debit.payeeKey)
        assertEquals("BNSB", Bank.name("TG-BNSBLB-T"))
        assertEquals("Nagrik ··0000", Bank.shown(Bank.label("BNSB", debit.account)))
    }
}
