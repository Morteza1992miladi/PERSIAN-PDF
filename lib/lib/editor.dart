import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:pdfrx/pdfrx.dart';
import 'package:share_plus/share_plus.dart';

import 'fonts.dart';

const _teal = Color(0xFF1F4E5F);

class Frag {
  final String text;
  final Rect r;
  Frag(this.text, this.r);
}

class Edit {
  String text;
  String fontKey;
  Edit(this.text, this.fontKey);
}

class Stroke {
  final List<Offset> pts = [];
  final Color color;
  final double width;
  Stroke(this.color, this.width);
}

Future<Uint8List> renderPng(PdfPage page, double scale) async {
  final w = (page.width * scale).round();
  final h = (page.height * scale).round();
  final img = await page.render(width: w, height: h, fullWidth: w.toDouble(), fullHeight: h.toDouble());
  final uiImg = await img!.createImage();
  img.dispose();
  final bd = await uiImg.toByteData(format: ui.ImageByteFormat.png);
  return bd!.buffer.asUint8List();
}

class EditorPage extends StatefulWidget {
  final String path;
  final int initialPage;
  const EditorPage({super.key, required this.path, this.initialPage = 0});

  @override
  State<EditorPage> createState() => _EditorPageState();
}

class _EditorPageState extends State<EditorPage> {
  PdfDocument? doc;
  int pageIdx = 0;
  Uint8List? png;
  final fragsByPage = <int, List<Frag>>{};
  final edits = <int, Map<int, Edit>>{};
  final strokes = <int, List<Stroke>>{};
  int? sel;
  String selFont = 'vazir';
  bool pen = false;
  Color penColor = Colors.black;
  double penW = 2;
  bool saving = false;
  final tc = TextEditingController();

  List<Frag> get frags => fragsByPage[pageIdx] ?? const [];
  List<Stroke> get pageStrokes => strokes.putIfAbsent(pageIdx, () => []);

  @override
  void initState() {
    super.initState();
    pageIdx = math.max(0, widget.initialPage);
    _init();
  }

  Future<void> _init() async {
    doc = await PdfDocument.openFile(widget.path);
    if (pageIdx >= doc!.pages.length) pageIdx = 0;
    await _loadPage();
  }

  Future<void> _loadPage() async {
    setState(() {
      png = null;
      sel = null;
    });
    final page = doc!.pages[pageIdx];
    final bytes = await renderPng(page, 2);
    if (!fragsByPage.containsKey(pageIdx)) {
      final PdfPageText? t = await page.loadText();
      final list = <Frag>[];
      for (final f in t?.fragments ?? const <PdfPageTextFragment>[]) {
        if (f.text.trim().isEmpty) continue;
        final b = f.bounds;
        list.add(Frag(f.text, Rect.fromLTRB(b.left, page.height - b.top, b.right, page.height - b.bottom)));
      }
      fragsByPage[pageIdx] = list;
    }
    if (mounted) setState(() => png = bytes);
  }

  void _select(int i) {
    final existing = edits[pageIdx]?[i];
    setState(() {
      sel = i;
      selFont = existing?.fontKey ?? guessFont(frags[i].text);
      tc.text = existing?.text ?? frags[i].text;
    });
  }

  Edit _current() =>
      edits.putIfAbsent(pageIdx, () => {}).putIfAbsent(sel!, () => Edit(frags[sel!].text, selFont));

  void _goPage(int d) {
    final n = pageIdx + d;
    if (doc == null || n < 0 || n >= doc!.pages.length) return;
    pageIdx = n;
    _loadPage();
  }

  Future<void> _save() async {
    setState(() => saving = true);
    try {
      final out = pw.Document();
      final cache = <String, pw.Font>{};
      for (int p = 0; p < doc!.pages.length; p++) {
        final page = doc!.pages[p];
        final img = await renderPng(page, 2);
        final pw_ = page.width, ph = page.height;
        final ws = <pw.Widget>[
          pw.Positioned(left: 0, top: 0, child: pw.Image(pw.MemoryImage(img), width: pw_, height: ph, fit: pw.BoxFit.fill)),
        ];
        final fr = fragsByPage[p] ?? const <Frag>[];
        for (final e in (edits[p] ?? const <int, Edit>{}).entries) {
          final r = fr[e.key].r;
          final f = cache[e.value.fontKey] ??= await fontByKey(e.value.fontKey).pdf();
          ws.add(pw.Positioned(
            left: r.left,
            top: r.top,
            child: pw.Container(
              width: r.width,
              height: r.height,
              color: PdfColors.white,
              alignment: pw.Alignment.center,
              child: pw.FittedBox(
                child: pw.Text(
                  e.value.text,
                  textDirection: isRtl(e.value.text) ? pw.TextDirection.rtl : pw.TextDirection.ltr,
                  style: pw.TextStyle(font: f, fontSize: math.max(r.height, 4)),
                ),
              ),
            ),
          ));
        }
        final st = strokes[p] ?? const <Stroke>[];
        if (st.isNotEmpty) {
          ws.add(pw.Positioned(
            left: 0,
            top: 0,
            child: pw.CustomPaint(
              size: PdfPoint(pw_, ph),
              painter: (PdfGraphics g, PdfPoint size) {
                for (final s in st) {
                  if (s.pts.length < 2) continue;
                  g.setStrokeColor(PdfColor.fromInt(s.color.value));
                  g.setLineWidth(s.width);
                  g.setLineCap(PdfLineCap.round);
                  g.setLineJoin(PdfLineJoin.round);
                  g.moveTo(s.pts.first.dx, size.y - s.pts.first.dy);
                  for (final pt in s.pts.skip(1)) {
                    g.lineTo(pt.dx, size.y - pt.dy);
                  }
                  g.strokePath();
                }
              },
            ),
          ));
        }
        out.addPage(pw.Page(
          pageFormat: PdfPageFormat(pw_, ph),
          margin: pw.EdgeInsets.zero,
          build: (_) => pw.SizedBox(width: pw_, height: ph, child: pw.Stack(children: ws)),
        ));
      }
      final bytes = await out.save();
      final name = 'edited_${widget.path.split('/').last}';
      String? saved;
      try {
        saved = await FilePicker.platform.saveFile(dialogTitle: 'ذخیره PDF', fileName: name, bytes: bytes);
      } catch (_) {}
      if (saved == null) {
        final dir = await getApplicationDocumentsDirectory();
        final f = File('${dir.path}/$name');
        await f.writeAsBytes(bytes);
        await Share.shareXFiles([XFile(f.path)], text: name);
      }
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('فایل ذخیره شد')));
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('خطا در ذخیره: $e')));
      }
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final total = doc?.pages.length ?? 0;
    return Scaffold(
      appBar: AppBar(
        title: Text('ویرایش · صفحه ${pageIdx + 1} از $total'),
        actions: [
          IconButton(tooltip: 'صفحه قبل', onPressed: () => _goPage(-1), icon: const Icon(Icons.chevron_right)),
          IconButton(tooltip: 'صفحه بعد', onPressed: () => _goPage(1), icon: const Icon(Icons.chevron_left)),
          IconButton(
            tooltip: 'قلم',
            onPressed: () => setState(() {
              pen = !pen;
              sel = null;
            }),
            icon: Icon(pen ? Icons.draw : Icons.draw_outlined, color: pen ? _teal : null),
          ),
          saving
              ? const Padding(padding: EdgeInsets.all(14), child: SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2)))
              : IconButton(tooltip: 'ذخیره', onPressed: _save, icon: const Icon(Icons.save_alt)),
        ],
      ),
      body: Column(children: [
        Expanded(child: png == null ? const Center(child: CircularProgressIndicator()) : _pageView()),
        _panel(),
      ]),
    );
  }

  Widget _pageView() {
    final page = doc!.pages[pageIdx];
    return SingleChildScrollView(
      physics: pen ? const NeverScrollableScrollPhysics() : null,
      padding: const EdgeInsets.all(8),
      child: LayoutBuilder(builder: (ctx, c) {
        final s = c.maxWidth / page.width;
        return Material(
          elevation: 4,
          child: SizedBox(
            width: c.maxWidth,
            height: page.height * s,
            child: GestureDetector(
              onPanStart: pen ? (d) => setState(() => pageStrokes.add(Stroke(penColor, penW)..pts.add(d.localPosition / s))) : null,
              onPanUpdate: pen ? (d) => setState(() => pageStrokes.last.pts.add(d.localPosition / s)) : null,
              child: Stack(children: [
                Positioned.fill(child: Image.memory(png!, fit: BoxFit.fill, gaplessPlayback: true)),
                for (int i = 0; i < frags.length; i++)
                  Positioned(
                    left: frags[i].r.left * s,
                    top: frags[i].r.top * s,
                    width: math.max(frags[i].r.width * s, 6),
                    height: math.max(frags[i].r.height * s, 6),
                    child: _fragBox(i, s),
                  ),
                Positioned.fill(child: IgnorePointer(child: CustomPaint(painter: _StrokePainter(pageStrokes, s)))),
              ]),
            ),
          ),
        );
      }),
    );
  }

  Widget _fragBox(int i, double s) {
    final e = edits[pageIdx]?[i];
    final selected = sel == i;
    return GestureDetector(
      onTap: pen ? null : () => _select(i),
      child: Container(
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: e != null ? Colors.white : (selected ? const Color(0x331F4E5F) : Colors.transparent),
          border: selected ? Border.all(color: _teal, width: 1.5) : null,
        ),
        child: e == null
            ? null
            : FittedBox(
                child: Text(
                  e.text,
                  textDirection: isRtl(e.text) ? TextDirection.rtl : TextDirection.ltr,
                  style: fontByKey(e.fontKey).style(frags[i].r.height * s).copyWith(color: Colors.black),
                ),
              ),
      ),
    );
  }

  Widget _panel() {
    final dark = BoxDecoration(color: const Color(0xFF1E1B16), borderRadius: BorderRadius.circular(20));
    const light = TextStyle(color: Color(0xFFF6F1E7));
    if (pen) {
      return Container(
        margin: const EdgeInsets.all(12),
        padding: const EdgeInsets.all(12),
        decoration: dark,
        child: Row(children: [
          for (final c in [Colors.black, const Color(0xFF8A2D2D), const Color(0xFF2F6FB0), const Color(0xFFC99A2E)])
            GestureDetector(
              onTap: () => setState(() => penColor = c),
              child: Container(
                margin: const EdgeInsets.only(left: 8),
                width: 32,
                height: 32,
                decoration: BoxDecoration(
                  color: c,
                  shape: BoxShape.circle,
                  border: Border.all(color: penColor == c ? const Color(0xFF7FD1A8) : Colors.white24, width: 3),
                ),
              ),
            ),
          Expanded(child: Slider(value: penW, min: 0.5, max: 8, onChanged: (v) => setState(() => penW = v))),
          IconButton(
            tooltip: 'واگرد',
            color: Colors.white,
            onPressed: pageStrokes.isEmpty ? null : () => setState(() => pageStrokes.removeLast()),
            icon: const Icon(Icons.undo),
          ),
        ]),
      );
    }
    if (sel == null) {
      return Container(
        margin: const EdgeInsets.all(12),
        padding: const EdgeInsets.all(16),
        decoration: dark,
        child: const Text('روی هر متن در صفحه بزنید تا با فونت خودش ویرایش شود. برای نوشتن با قلم، آیکون قلم را بزنید.', style: light),
      );
    }
    final f = fontByKey(selFont);
    return Container(
      margin: const EdgeInsets.all(12),
      padding: const EdgeInsets.all(12),
      decoration: dark,
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          const Icon(Icons.check_circle, color: Color(0xFF7FD1A8), size: 18),
          const SizedBox(width: 6),
          Text('فونت: ${f.name}', style: light.copyWith(fontWeight: FontWeight.bold)),
          const Spacer(),
          TextButton(
            onPressed: () => setState(() {
              edits[pageIdx]?.remove(sel);
              tc.text = frags[sel!].text;
            }),
            child: const Text('برگرداندن'),
          ),
        ]),
        const SizedBox(height: 8),
        TextField(
          controller: tc,
          maxLines: 3,
          minLines: 1,
          textDirection: isRtl(tc.text) ? TextDirection.rtl : TextDirection.ltr,
          style: f.style(22).copyWith(color: Colors.black),
          decoration: InputDecoration(filled: true, fillColor: const Color(0xFFFFFDF8), border: OutlineInputBorder(borderRadius: BorderRadius.circular(12))),
          onChanged: (v) => setState(() => _current().text = v),
        ),
        const SizedBox(height: 8),
        SizedBox(
          height: 44,
          child: ListView(scrollDirection: Axis.horizontal, children: [
            for (final af in appFonts)
              Padding(
                padding: const EdgeInsets.only(left: 6),
                child: ChoiceChip(
                  selected: af.key == selFont,
                  label: Text(af.name, style: af.style(14)),
                  onSelected: (_) => setState(() {
                    selFont = af.key;
                    _current().fontKey = af.key;
                  }),
                ),
              ),
          ]),
        ),
      ]),
    );
  }
}

class _StrokePainter extends CustomPainter {
  final List<Stroke> strokes;
  final double s;
  _StrokePainter(this.strokes, this.s);

  @override
  void paint(Canvas canvas, Size size) {
    for (final st in strokes) {
      if (st.pts.length < 2) continue;
      final paint = Paint()
        ..color = st.color
        ..strokeWidth = st.width * s
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round;
      final path = Path()..moveTo(st.pts.first.dx * s, st.pts.first.dy * s);
      for (final p in st.pts.skip(1)) {
        path.lineTo(p.dx * s, p.dy * s);
      }
      canvas.drawPath(path, paint);
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => true;
}
