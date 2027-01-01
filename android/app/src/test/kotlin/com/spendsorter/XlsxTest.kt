package com.spendsorter

import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test
import java.io.ByteArrayInputStream
import java.io.ByteArrayOutputStream
import java.io.File
import java.util.zip.ZipInputStream
import javax.xml.parsers.DocumentBuilderFactory

class XlsxTest {
    @Test
    fun workbookIsValidXmlAndKeepsValues() {
        val out = ByteArrayOutputStream()
        Xlsx.write(
            out,
            listOf(
                listOf("Date", "Time", "Bank", "Name", "Label", "Debit", "Credit", "Note", "Reference", "Seen in"),
                listOf(46388, "09:05", "HDFC", "A & B <Stores> \u0001", "Food", 1234.5, null, "=1+1 🍔", "100000000001", "SMS"),
            ),
        )
        File(System.getProperty("java.io.tmpdir"), "spendsorter-sample.xlsx").writeBytes(out.toByteArray())
        val parts = mutableMapOf<String, String>()
        ZipInputStream(ByteArrayInputStream(out.toByteArray())).use { zip ->
            while (true) {
                val entry = zip.nextEntry ?: break
                val bytes = zip.readBytes()
                DocumentBuilderFactory.newInstance().newDocumentBuilder().parse(ByteArrayInputStream(bytes))
                parts[entry.name] = String(bytes, Charsets.UTF_8)
            }
        }
        assertEquals(6, parts.size)
        val sheet = parts.getValue("xl/worksheets/sheet1.xml")
        assertTrue(sheet.contains("A &amp; B &lt;Stores&gt; </t>"))
        assertTrue(sheet.contains("<c r=\"F2\" s=\"3\"><v>1234.5</v></c>"))
        assertTrue(sheet.contains("<c r=\"A2\" s=\"2\"><v>46388</v></c>"))
        assertTrue(sheet.contains("=1+1 🍔</t>"))
        assertTrue(sheet.contains("<autoFilter ref=\"A1:J2\"/>"))
    }
}
