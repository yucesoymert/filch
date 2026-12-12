import Foundation
@testable import FilchCore

// Synthetic bulletin in TCMB's format (values made up).
func bulletin(_ tarih: String) -> Data {
    Data("""
    <?xml version="1.0" encoding="UTF-8"?>
    <Tarih_Date Tarih="\(tarih)" Date="x" Bulten_No="2026/1">
      <Currency CrossOrder="0" Kod="USD" CurrencyCode="USD"><Unit>1</Unit>
        <ForexBuying>50.0000</ForexBuying><ForexSelling>51.1107</ForexSelling></Currency>
      <Currency CrossOrder="12" Kod="JPY" CurrencyCode="JPY"><Unit>100</Unit>
        <ForexBuying>31.0000</ForexBuying><ForexSelling>31.7757</ForexSelling></Currency>
      <Currency CrossOrder="20" Kod="XDR" CurrencyCode="XDR"><Unit>1</Unit>
        <ForexBuying>69.1</ForexBuying><ForexSelling/></Currency>
    </Tarih_Date>
    """.utf8)
}

// Synthetic Apple receipts (made-up values), shaped like the real EN plain-text and TR HTML mails.
func appleReceiptEN(day: String = "27 Nov 2026", total: String = "$9.99") -> String {
    """
    Receipt
    Apple Account: someone@example.com
    Date: \(day)
    Order ID: MTX12AB34C
    Document No.: 123456789012
    App Store
    Gem Pack (In-App Purchase)
    Renews 27 Dec 2026
    \(total)
    Subtotal \(total)
    Tax $0.00
    TOTAL \(total)
    """
}

let appleReceiptTRHTML = """
<html><head><style>td { color: #333 }</style></head><body><table>
<tr><td>TARİH:</td><td>27 Kas 2026</td></tr>
<tr><td>SİPARİŞ NO:</td><td>MTZ98YX76W</td></tr>
<tr><td>Ara Toplam</td><td>₺840,00</td></tr>
<tr><td>KDV %20</td><td>₺167,98</td></tr>
<tr><td>TOPLAM</td><td>&#8378;1.007,98</td></tr>
</table><img src="https://tracker.example/pixel.gif"></body></html>
"""

func mail(_ id: String = "m1", subject: String = "Your receipt from Apple.", text: String = appleReceiptEN(),
          from: String = "Apple <no_reply@email.apple.com>") -> MailMessage {
    MailMessage(id: id, from: from, subject: subject,
                date: ISO8601DateFormatter().date(from: "2026-11-27T10:00:00Z")!, text: text)
}
