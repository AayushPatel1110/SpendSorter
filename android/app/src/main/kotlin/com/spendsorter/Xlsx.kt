package com.spendsorter

import java.io.OutputStream
import java.util.zip.ZipEntry
import java.util.zip.ZipOutputStream

/** Writes one sheet as an Excel workbook. An .xlsx file is a zip of small XML files. */
object Xlsx {
    private val WIDTHS = listOf(13, 8, 14, 30, 16, 14, 14, 30, 20, 18)
    private const val DATE_COLUMN = 0
    private val MONEY_COLUMNS = setOf(5, 6)

    private const val HEAD = "<?xml version=\"1.0\" encoding=\"UTF-8\" standalone=\"yes\"?>"
    private const val MAIN = "http://schemas.openxmlformats.org/spreadsheetml/2006/main"
    private const val RELS = "http://schemas.openxmlformats.org/package/2006/relationships"
    private const val DOC = "http://schemas.openxmlformats.org/officeDocument/2006/relationships"
    private const val TYPE = "application/vnd.openxmlformats-officedocument.spreadsheetml"

    /** The first row is the headings. Numbers stay numbers; text can never run as a formula. */
    fun write(to: OutputStream, rows: List<List<Any?>>) {
        ZipOutputStream(to).use { zip ->
            fun add(name: String, body: String) {
                zip.putNextEntry(ZipEntry(name))
                zip.write((HEAD + body).toByteArray(Charsets.UTF_8))
                zip.closeEntry()
            }
            add(
                "[Content_Types].xml",
                "<Types xmlns=\"http://schemas.openxmlformats.org/package/2006/content-types\">" +
                    "<Default Extension=\"rels\" ContentType=\"application/vnd.openxmlformats-package.relationships+xml\"/>" +
                    "<Default Extension=\"xml\" ContentType=\"application/xml\"/>" +
                    "<Override PartName=\"/xl/workbook.xml\" ContentType=\"$TYPE.sheet.main+xml\"/>" +
                    "<Override PartName=\"/xl/worksheets/sheet1.xml\" ContentType=\"$TYPE.worksheet+xml\"/>" +
                    "<Override PartName=\"/xl/styles.xml\" ContentType=\"$TYPE.styles+xml\"/>" +
                    "</Types>",
            )
            add(
                "_rels/.rels",
                "<Relationships xmlns=\"$RELS\"><Relationship Id=\"rId1\" Type=\"$DOC/officeDocument\" Target=\"xl/workbook.xml\"/></Relationships>",
            )
            add(
                "xl/workbook.xml",
                "<workbook xmlns=\"$MAIN\" xmlns:r=\"$DOC\"><sheets><sheet name=\"Payments\" sheetId=\"1\" r:id=\"rId1\"/></sheets></workbook>",
            )
            add(
                "xl/_rels/workbook.xml.rels",
                "<Relationships xmlns=\"$RELS\">" +
                    "<Relationship Id=\"rId1\" Type=\"$DOC/worksheet\" Target=\"worksheets/sheet1.xml\"/>" +
                    "<Relationship Id=\"rId2\" Type=\"$DOC/styles\" Target=\"styles.xml\"/>" +
                    "</Relationships>",
            )
            // Styles: 0 plain, 1 heading, 2 date, 3 money.
            add(
                "xl/styles.xml",
                "<styleSheet xmlns=\"$MAIN\">" +
                    "<fonts count=\"2\"><font><sz val=\"11\"/><name val=\"Calibri\"/></font><font><b/><sz val=\"11\"/><name val=\"Calibri\"/></font></fonts>" +
                    "<fills count=\"2\"><fill><patternFill patternType=\"none\"/></fill><fill><patternFill patternType=\"gray125\"/></fill></fills>" +
                    "<borders count=\"1\"><border><left/><right/><top/><bottom/><diagonal/></border></borders>" +
                    "<cellStyleXfs count=\"1\"><xf/></cellStyleXfs>" +
                    "<cellXfs count=\"4\"><xf xfId=\"0\"/><xf xfId=\"0\" fontId=\"1\" applyFont=\"1\"/>" +
                    "<xf xfId=\"0\" numFmtId=\"15\" applyNumberFormat=\"1\"/><xf xfId=\"0\" numFmtId=\"4\" applyNumberFormat=\"1\"/></cellXfs>" +
                    "<cellStyles count=\"1\"><cellStyle name=\"Normal\" xfId=\"0\" builtinId=\"0\"/></cellStyles>" +
                    "</styleSheet>",
            )
            add("xl/worksheets/sheet1.xml", sheet(rows))
        }
    }

    private fun sheet(rows: List<List<Any?>>): String {
        val xml = StringBuilder("<worksheet xmlns=\"$MAIN\">")
        xml.append("<sheetViews><sheetView workbookViewId=\"0\"><pane ySplit=\"1\" topLeftCell=\"A2\" activePane=\"bottomLeft\" state=\"frozen\"/></sheetView></sheetViews><cols>")
        WIDTHS.forEachIndexed { i, width -> xml.append("<col min=\"${i + 1}\" max=\"${i + 1}\" width=\"$width\" customWidth=\"1\"/>") }
        xml.append("</cols><sheetData>")
        rows.forEachIndexed { r, row ->
            xml.append("<row r=\"${r + 1}\">")
            row.forEachIndexed cell@{ c, value ->
                if (value == null || value == "") return@cell
                val at = "${'A' + c}${r + 1}"
                if (value is Number) {
                    val style = if (c == DATE_COLUMN) 2 else if (c in MONEY_COLUMNS) 3 else 0
                    xml.append("<c r=\"$at\" s=\"$style\"><v>$value</v></c>")
                } else {
                    val style = if (r == 0) 1 else 0
                    xml.append("<c r=\"$at\" s=\"$style\" t=\"inlineStr\"><is><t xml:space=\"preserve\">${escape(value.toString())}</t></is></c>")
                }
            }
            xml.append("</row>")
        }
        xml.append("</sheetData>")
        // Gives every heading a drop-down to filter and sort by.
        if (rows.isNotEmpty()) xml.append("<autoFilter ref=\"A1:${'A' + rows[0].size - 1}${rows.size}\"/>")
        return xml.append("</worksheet>").toString()
    }

    /** XML allows no control characters or half emoji, and Excel refuses a file with either. */
    private fun escape(text: String): String {
        val out = StringBuilder()
        var i = 0
        while (i < text.length) {
            val point = text.codePointAt(i)
            i += Character.charCount(point)
            when {
                point == '&'.code -> out.append("&amp;")
                point == '<'.code -> out.append("&lt;")
                point == '>'.code -> out.append("&gt;")
                point == 9 || point == 10 || point in 0x20..0xD7FF || point in 0xE000..0xFFFD || point >= 0x10000 ->
                    out.appendCodePoint(point)
            }
        }
        return out.toString()
    }
}
