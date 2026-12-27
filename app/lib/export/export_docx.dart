import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:core/core.dart';

import '../blocks/table_block.dart';
import '../page/ink_clusters.dart';
import '../page/page_layout.dart';
import 'export_data.dart';

/// Export sešitu do Wordu (.docx). Word nemá volnou stránku, takže se
/// zápisy seřadí shora dolů: text jako odstavce, tabulky jako tabulky
/// Wordu, fotky a rukopis jako obrázky, pod rukopisem jeho přepis.
Future<Uint8List> exportDocx(
  ExportData d, {
  Future<Uint8List?> Function(InkCluster cluster)? renderInk,
}) async {
  final render = renderInk ?? (c) => renderClusterPng(c);
  // Šířka textu na listu A4 s okraji 2 cm: 17 cm v EMU (1 cm = 360000).
  const textWidthEmu = 17 * 360000;
  const emuPerUnit = textWidthEmu / PageLayout.width;

  final items = <(double, Object)>[
    for (final b in d.blocks) ((b.data['y'] as num).toDouble(), b),
    for (final c in d.clusters) (c.bounds!.top, c),
  ]..sort((a, b) => a.$1.compareTo(b.$1));

  final body = StringBuffer();
  final media = <String, Uint8List>{};
  final rels = StringBuffer();
  var imageId = 0;

  String image(Uint8List bytes, double wUnits, double hUnits) {
    imageId++;
    final ext = isPng(bytes) ? 'png' : 'jpeg';
    final name = 'image$imageId.$ext';
    media['word/media/$name'] = bytes;
    final rid = 'rIdImg$imageId';
    rels.write(
      '<Relationship Id="$rid" '
      'Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/image" '
      'Target="media/$name"/>',
    );
    var cx = (wUnits * emuPerUnit).round();
    var cy = (hUnits * emuPerUnit).round();
    if (cx > textWidthEmu) {
      cy = (cy * textWidthEmu / cx).round();
      cx = textWidthEmu;
    }
    return '<w:p><w:r><w:drawing>'
        '<wp:inline distT="0" distB="0" distL="0" distR="0">'
        '<wp:extent cx="$cx" cy="$cy"/>'
        '<wp:docPr id="$imageId" name="Obrázek $imageId"/>'
        '<a:graphic xmlns:a="http://schemas.openxmlformats.org/drawingml/2006/main">'
        '<a:graphicData uri="http://schemas.openxmlformats.org/drawingml/2006/picture">'
        '<pic:pic xmlns:pic="http://schemas.openxmlformats.org/drawingml/2006/picture">'
        '<pic:nvPicPr><pic:cNvPr id="$imageId" name="$name"/><pic:cNvPicPr/></pic:nvPicPr>'
        '<pic:blipFill><a:blip r:embed="$rid"/><a:stretch><a:fillRect/></a:stretch></pic:blipFill>'
        '<pic:spPr><a:xfrm><a:off x="0" y="0"/><a:ext cx="$cx" cy="$cy"/></a:xfrm>'
        '<a:prstGeom prst="rect"><a:avLst/></a:prstGeom></pic:spPr>'
        '</pic:pic></a:graphicData></a:graphic></wp:inline></w:drawing></w:r></w:p>';
  }

  body.write(_paragraph(d.notebook.title, style: 'Title'));
  for (final (_, item) in items) {
    if (item is Block) {
      switch (item.type) {
        case BlockType.text:
          for (final line in item.text.split('\n')) {
            body.write(_paragraph(line));
          }
        case BlockType.photo:
          body.write(
            image(
              d.photos[item.id]!,
              (item.data['w'] as num?)?.toDouble() ?? 400,
              (item.data['h'] as num?)?.toDouble() ?? 300,
            ),
          );
        case BlockType.table:
          body
            ..write(_table(item))
            ..write(_paragraph(''));
        default:
          break;
      }
    } else {
      final c = item as InkCluster;
      final png = await render(c);
      final r = c.bounds!;
      if (png != null) {
        body.write(image(png, r.width + 12, r.height + 12));
      }
      final String text = c.recognized;
      if (text.isNotEmpty) {
        for (final line in text.split('\n')) {
          body.write(_paragraph(line, color: '2E7D32', italic: true));
        }
      }
    }
  }

  final document =
      '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
      '<w:document xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main" '
      'xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships" '
      'xmlns:wp="http://schemas.openxmlformats.org/drawingml/2006/wordprocessingDrawing">'
      '<w:body>$body'
      '<w:sectPr><w:pgSz w:w="11906" w:h="16838"/>'
      '<w:pgMar w:top="1134" w:right="1134" w:bottom="1134" w:left="1134" '
      'w:header="567" w:footer="567" w:gutter="0"/></w:sectPr>'
      '</w:body></w:document>';

  final archive = Archive();
  void add(String name, List<int> bytes) =>
      archive.addFile(ArchiveFile(name, bytes.length, bytes));
  void addText(String name, String text) => add(name, utf8.encode(text));

  addText(
    '[Content_Types].xml',
    '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
        '<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">'
        '<Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/>'
        '<Default Extension="xml" ContentType="application/xml"/>'
        '<Default Extension="png" ContentType="image/png"/>'
        '<Default Extension="jpeg" ContentType="image/jpeg"/>'
        '<Override PartName="/word/document.xml" '
        'ContentType="application/vnd.openxmlformats-officedocument.wordprocessingml.document.main+xml"/>'
        '<Override PartName="/word/styles.xml" '
        'ContentType="application/vnd.openxmlformats-officedocument.wordprocessingml.styles+xml"/>'
        '</Types>',
  );
  addText(
    '_rels/.rels',
    '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
        '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
        '<Relationship Id="rId1" '
        'Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument" '
        'Target="word/document.xml"/></Relationships>',
  );
  addText(
    'word/_rels/document.xml.rels',
    '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
        '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
        '<Relationship Id="rIdStyles" '
        'Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/styles" '
        'Target="styles.xml"/>$rels</Relationships>',
  );
  addText('word/styles.xml', _styles);
  addText('word/document.xml', document);
  media.forEach(add);
  return Uint8List.fromList(ZipEncoder().encode(archive));
}

String _esc(String s) => s
    .replaceAll('&', '&amp;')
    .replaceAll('<', '&lt;')
    .replaceAll('>', '&gt;')
    .replaceAll('"', '&quot;');

String _paragraph(
  String text, {
  String? style,
  String? color,
  bool italic = false,
  bool bold = false,
  String? align,
}) {
  final pPr = StringBuffer();
  if (style != null) pPr.write('<w:pStyle w:val="$style"/>');
  if (align != null) pPr.write('<w:jc w:val="$align"/>');
  final rPr = StringBuffer();
  if (bold) rPr.write('<w:b/>');
  if (italic) rPr.write('<w:i/>');
  if (color != null) rPr.write('<w:color w:val="$color"/>');
  return '<w:p>${pPr.isEmpty ? '' : '<w:pPr>$pPr</w:pPr>'}'
      '<w:r>${rPr.isEmpty ? '' : '<w:rPr>$rPr</w:rPr>'}'
      '<w:t xml:space="preserve">${_esc(text)}</w:t></w:r></w:p>';
}

String _hex(int argb) =>
    (argb & 0xFFFFFF).toRadixString(16).padLeft(6, '0').toUpperCase();

String _table(Block b) {
  final rows = (b.data['rows'] as num?)?.toInt() ?? 3;
  final cols = (b.data['cols'] as num?)?.toInt() ?? 3;
  final cells = <String, String>{
    for (final e in ((b.data['cells'] as Map?) ?? const {}).entries)
      e.key as String: e.value as String,
  };
  final fmt = <String, CellFormat>{
    for (final e in ((b.data['fmt'] as Map?) ?? const {}).entries)
      e.key as String: CellFormat.fromJson(
        (e.value as Map).cast<String, Object?>(),
      ),
  };
  final sheet = Sheet(cells);
  // Šířka sloupce v twipech: buňka 110 jednotek × 1,4 na 17 cm / 1000.
  final colTwips =
      (TableBlockView.cellWidth *
              PageLayout.tableScale *
              9638 /
              PageLayout.width)
          .round();
  final out = StringBuffer(
    '<w:tbl><w:tblPr><w:tblStyle w:val="TableGrid"/><w:tblW w:w="0" w:type="auto"/>'
    '<w:tblBorders>'
    '<w:top w:val="single" w:sz="4" w:color="999999"/>'
    '<w:left w:val="single" w:sz="4" w:color="999999"/>'
    '<w:bottom w:val="single" w:sz="4" w:color="999999"/>'
    '<w:right w:val="single" w:sz="4" w:color="999999"/>'
    '<w:insideH w:val="single" w:sz="4" w:color="999999"/>'
    '<w:insideV w:val="single" w:sz="4" w:color="999999"/>'
    '</w:tblBorders></w:tblPr><w:tblGrid>',
  );
  for (var c = 0; c < cols; c++) {
    out.write('<w:gridCol w:w="$colTwips"/>');
  }
  out.write('</w:tblGrid>');
  for (var r = 0; r < rows; r++) {
    out.write('<w:tr>');
    for (var c = 0; c < cols; c++) {
      final addr = cellAddress(c, r);
      final f = fmt[addr] ?? const CellFormat();
      final v = sheet.valueOf(addr);
      final align = switch (f.align) {
        CellAlign.left => 'left',
        CellAlign.center => 'center',
        CellAlign.right => 'right',
        CellAlign.auto => v is NumberValue ? 'right' : 'left',
      };
      out.write(
        '<w:tc><w:tcPr><w:tcW w:w="$colTwips" w:type="dxa"/>'
        '${f.fill == null ? '' : '<w:shd w:val="clear" w:color="auto" w:fill="${_hex(f.fill!)}"/>'}'
        '</w:tcPr>'
        '${_paragraph(f.display(v), bold: f.bold, color: f.color == null ? null : _hex(f.color!), align: align)}'
        '</w:tc>',
      );
    }
    out.write('</w:tr>');
  }
  out.write('</w:tbl>');
  return out.toString();
}

const _styles =
    '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
    '<w:styles xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main">'
    '<w:docDefaults><w:rPrDefault><w:rPr>'
    '<w:rFonts w:ascii="Calibri" w:hAnsi="Calibri" w:cs="Calibri"/>'
    '<w:sz w:val="24"/><w:lang w:val="cs-CZ"/></w:rPr></w:rPrDefault>'
    '<w:pPrDefault><w:pPr><w:spacing w:after="120" w:line="276" w:lineRule="auto"/></w:pPr></w:pPrDefault>'
    '</w:docDefaults>'
    '<w:style w:type="paragraph" w:default="1" w:styleId="Normal"><w:name w:val="Normal"/></w:style>'
    '<w:style w:type="paragraph" w:styleId="Title"><w:name w:val="Title"/><w:basedOn w:val="Normal"/>'
    '<w:pPr><w:spacing w:after="240"/></w:pPr><w:rPr><w:b/><w:sz w:val="40"/></w:rPr></w:style>'
    '<w:style w:type="table" w:styleId="TableGrid"><w:name w:val="Table Grid"/>'
    '<w:tblPr><w:tblCellMar><w:left w:w="108" w:type="dxa"/><w:right w:w="108" w:type="dxa"/></w:tblCellMar></w:tblPr></w:style>'
    '</w:styles>';
